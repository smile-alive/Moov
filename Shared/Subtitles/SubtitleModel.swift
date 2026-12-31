import AetherEngine
import Combine
import Foundation
import OSLog
import Observation

@Observable @MainActor final class SubtitleModel {
    struct TrackItem: Identifiable, Equatable {
        let id: Int
        let key: SubtitleTrackKey
        let title: String
        let detail: String
        let isExternal: Bool
        let isBitmap: Bool
        let isASS: Bool

        /// ASS 使用默认样式，位图自带样式。
        var ignoresUserStyle: Bool { isASS || isBitmap }
    }

    private struct Session {
        let file: VideoFile
        let record: PlaybackRecord
        let store: PlaybackStore
    }

    private(set) var tracks: [TrackItem] = []
    private(set) var activeTrackID: Int?
    private var storedOffset: Double = 0
    private(set) var importError: String? {
        didSet { if importError != nil { importFailures += 1 } }
    }
    /// 连续两次导入可能报同一个错，用计数器才能每次都触发触感反馈。
    private(set) var importSuccesses = 0
    private(set) var importFailures = 0
    /// 面板通过 `isSessionLoaded` 观察会话变化。
    private var session: Session?

    var isSessionLoaded: Bool { session != nil }

    /// 写入会同步引擎、记录并延迟落盘，可直接用于 `Binding`。
    var offset: Double {
        get { storedOffset }
        set {
            guard let session else { return }
            storedOffset = SubtitleOffset.clamped(newValue)
            engine.setSoftwareSubtitleDelay(storedOffset)
            session.record.subtitleOffset = storedOffset
            // 长按 Stepper 时每 0.1 秒调整一次偏移，松手后再写入磁盘。
            offsetSaveTask?.cancel()
            offsetSaveTask = Task { [weak self] in
                guard (try? await Task.sleep(for: Self.offsetSaveDelay)) != nil else { return }
                self?.offsetSaveTask = nil
                self?.session?.store.save()
            }
        }
    }

    var activeTrack: TrackItem? {
        tracks.first { $0.id == activeTrackID }
    }

    @ObservationIgnored private let engine: AetherEngine
    @ObservationIgnored private let log = Logger(subsystem: "app.moov.Moov", category: "SubtitleModel")
    @ObservationIgnored private var subscriptions = Set<AnyCancellable>()
    @ObservationIgnored private var clock = SubtitleClock()
    @ObservationIgnored private var offsetSaveTask: Task<Void, Never>?

    private static let offsetSaveDelay: Duration = .milliseconds(500)

    init(engine: AetherEngine) {
        self.engine = engine
    }

    /// 最后查找外挂字幕，查找失败时其余配置仍然生效。
    func prepareLoad(for file: VideoFile, options: inout LoadOptions) throws {
        options.preferredSubtitleLanguages = PlayerSettings.preferredSubtitleLanguages()
        // 播放器不使用 libass，无需加载 MKV 附带的 ASS 字体。
        options.skipsContainerAttachments = true
        engine.maximumSubtitleOffsetSeconds = SubtitleOffset.limit
        // 此时引擎已停止读取上次转码的字幕。
        try? FileManager.default.removeItem(at: SubtitleTranscoder.directory)
        options.externalSubtitles = try SubtitleMatcher.matches(for: file.url).map {
            ExternalSubtitleTrack(
                url: SubtitleTranscoder.playableURL(for: $0.url),
                name: $0.url.lastPathComponent,
                language: SubtitleMatcher.language(forTag: $0.tag))
        }
    }

    func sessionDidLoad(file: VideoFile, record: PlaybackRecord, store: PlaybackStore) {
        session = Session(file: file, record: record, store: store)
        storedOffset = SubtitleOffset.clamped(record.subtitleOffset)
        engine.setSoftwareSubtitleDelay(storedOffset)
        subscribe()
        switch SubtitleSelectionPolicy.initialChoice(saved: record.subtitleKey, activeID: activeTrackID, tracks: tracks)
        {
        case .keep: break
        case .off: apply(trackID: nil)
        case .track(let id): if id != activeTrackID { apply(trackID: id) }
        }
    }

    func sessionWillEnd() {
        if let offsetSaveTask {
            offsetSaveTask.cancel()
            self.offsetSaveTask = nil
            session?.store.save()
        }
        session = nil
        subscriptions.removeAll()
        clock = SubtitleClock()
        tracks = []
        activeTrackID = nil
        importError = nil
    }

    @discardableResult
    func select(trackID: Int?) -> Bool {
        guard let session, let key = SubtitleSelectionPolicy.persistedKey(forTrackID: trackID, tracks: tracks) else {
            return false
        }
        apply(trackID: trackID)
        session.record.subtitleKey = key.rawValue
        session.store.save()
        return true
    }

    func importPickerFailed(_ error: Error) {
        log.error("subtitle picker failed: \(error.localizedDescription, privacy: .public)")
        importError = String(localized: "Can't read the selected file: \(error.localizedDescription)")
    }

    func importSubtitle(from url: URL) async {
        importError = nil
        // 用户选择文件期间，播放会话可能已经结束。
        guard let session else {
            importError = String(localized: "Video is still loading. Try again in a moment.")
            return
        }
        let ext = url.pathExtension.lowercased()
        guard SubtitleMatcher.isSubtitle(url) else {
            importError = String(localized: "Unsupported subtitle format: .\(ext)")
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        do {
            let video = session.file.url
            let destination = try await OffMain.run { try Self.placeImport(url, besideVideo: video) }
            // 拷贝期间会话可能结束或换了视频。文件留在视频旁边，下次打开时自动加载。
            guard self.session?.file.url == video else { return }
            let name = destination.lastPathComponent
            let trackID: Int
            if let existing = tracks.first(where: { $0.key == .external(fileName: name) }) {
                trackID = existing.id
            } else {
                trackID =
                    engine.addExternalSubtitleTrack(
                        ExternalSubtitleTrack(url: SubtitleTranscoder.playableURL(for: destination), name: name)
                    ).id
            }
            if select(trackID: trackID) { importSuccesses += 1 }
        } catch {
            log.error("subtitle import failed: \(error, privacy: .public)")
            importError = String(localized: "Couldn't import the subtitle: \(error.localizedDescription)")
        }
    }

    /// 先拷进暂存目录再移到视频旁边，中断后不会留下残缺字幕。会阻塞调用线程。
    nonisolated static func placeImport(
        _ url: URL, besideVideo video: URL, staging: URL = LibraryFiles.importStaging
    ) throws -> URL {
        let fileManager = FileManager.default
        func exists(_ file: URL) -> Bool { fileManager.fileExists(atPath: file.path(percentEncoded: false)) }

        let existing = try SubtitleMatcher.importDestination(for: url, video: video)
        if exists(existing) { return existing }

        let batch = staging.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: batch, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: batch) }
        let staged = batch.appending(path: url.lastPathComponent)
        try FileCopy.copy(url, to: staged) { _ in }
        // 拷贝期间目标名可能被占用，重新分配。
        let destination = try SubtitleMatcher.importDestination(for: staged, video: video)
        if !exists(destination) { try fileManager.moveItem(at: staged, to: destination) }
        return destination
    }

    func activeCues(at date: Date) -> [SubtitleCue] {
        let sourceTime = clock.sourceTime(at: date)
        return engine.subtitleCues.filter {
            SubtitleOffset.isActive(start: $0.startTime, end: $0.endTime, sourceTime: sourceTime, offset: offset)
        }
    }

    /// `@Published` 在 `willSet` 中通知订阅者，此时读取引擎属性仍会得到旧值。
    private func subscribe() {
        subscriptions.removeAll()
        engine.$subtitleTracks
            .sink { [weak self] infos in
                guard let self else { return }
                self.tracks = infos.map { Self.item(for: $0, in: infos) }
            }
            .store(in: &subscriptions)
        engine.$activeSubtitleTrackIndex
            .sink { [weak self] in self?.activeTrackID = $0 }
            .store(in: &subscriptions)
        engine.clock.$sourceTime
            .sink { [weak self] time in self?.clock.tick(time, at: .now) }
            .store(in: &subscriptions)
        engine.$state
            .sink { [weak self] state in self?.clock.setRunning(state == .playing, at: .now) }
            .store(in: &subscriptions)
    }

    private func apply(trackID: Int?) {
        if let trackID {
            engine.selectSubtitleTrack(index: trackID)
        } else {
            engine.clearSubtitle()
        }
    }

    private static func item(for info: TrackInfo, in infos: [TrackInfo]) -> TrackItem {
        TrackItem(
            id: info.id,
            key: info.isExternal ? .external(fileName: info.name) : .embedded(streamIndex: info.id),
            title: TrackLabel.subtitleTitle(info, in: infos),
            detail: TrackLabel.subtitleDetail(isExternal: info.isExternal, language: info.language, codec: info.codec),
            isExternal: info.isExternal,
            isBitmap: SubtitleCodec.isBitmap(info.codec),
            isASS: SubtitleCodec.isASS(info.codec)
        )
    }
}
