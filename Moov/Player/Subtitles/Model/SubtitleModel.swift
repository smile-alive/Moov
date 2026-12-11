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

        /// ASS 按默认样式绘制、位图自带样式，用户的字幕样式设置对它们不生效（PRD 6.3）。
        var ignoresUserStyle: Bool { isASS || isBitmap }
    }

    /// 加载完成的视频会话。三者同时存在，选择、导入和偏移才能保存。
    private struct Session {
        let file: VideoFile
        let record: PlaybackRecord
        let store: PlaybackStore
    }

    private(set) var tracks: [TrackItem] = []
    private(set) var activeTrackID: Int?
    private(set) var offset: Double = 0
    private(set) var importError: String? {
        didSet { if importError != nil { importFailures += 1 } }
    }
    /// 手动导入字幕成功、失败各加一，只用来触发触感。不用 `importError` 触发，因为
    /// 它在一次导入里先清空再赋值，连着两次同样的错误看不出变化。
    private(set) var importSuccesses = 0
    private(set) var importFailures = 0
    /// 不能标 `@ObservationIgnored`，因为面板靠 `isSessionLoaded` 启用。
    private var session: Session?

    /// 视频加载完成、选择能保存时为 true。在此之前选轨、导入和偏移调整都不生效，面板据此禁用。
    var isSessionLoaded: Bool { session != nil }

    var activeTrack: TrackItem? {
        tracks.first { $0.id == activeTrackID }
    }

    @ObservationIgnored private let engine: AetherEngine
    @ObservationIgnored private let log = Logger(subsystem: "dev.moov.app", category: "SubtitleModel")
    @ObservationIgnored private var subscriptions = Set<AnyCancellable>()
    @ObservationIgnored private var clock = SubtitleClock()
    @ObservationIgnored private var offsetSaveTask: Task<Void, Never>?

    private static let offsetSaveDelay: Duration = .milliseconds(500)

    init(engine: AetherEngine) {
        self.engine = engine
    }

    /// 声明引擎的字幕配置和视频旁的外挂字幕。内嵌轨道在加载完成后再选。
    /// 只有外挂字幕发现会抛错，放在最后，失败时其余配置已经生效。
    func prepareLoad(for file: VideoFile, options: inout LoadOptions) throws {
        options.preferredSubtitleLanguages = PlayerSettings.preferredSubtitleLanguages()
        // 没有 libass，用不上 MKV 里附带的 ASS 字体，不读它们。
        // ASS 标记不靠这个开关去掉，preserveASSMarkup 默认关，引擎交出的 cue 已是纯文本。
        options.skipsContainerAttachments = true
        // 引擎要保证 UI 允许的最大偏移下，字幕条仍然取得到。
        engine.maximumSubtitleOffsetSeconds = SubtitleOffset.limit
        // 可以放心删，因为准备加载前引擎已经停了。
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
        offset = SubtitleOffset.clamped(record.subtitleOffset)
        engine.setSoftwareSubtitleDelay(offset)
        subscribe()
        switch SubtitleSelectionPolicy.initialChoice(saved: record.subtitleKey, activeID: activeTrackID, tracks: tracks)
        {
        case .keep: break
        case .off: apply(trackID: nil)
        case .track(let id): if id != activeTrackID { apply(trackID: id) }
        }
    }

    func sessionWillEnd() {
        // 还在等合并的偏移先落盘，session 马上要清掉。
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

    /// `nil` 表示关闭字幕。选择会保存，下次打开这个视频时沿用。返回选择有没有生效。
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

    func setOffset(_ value: Double) {
        guard let session else { return }
        offset = SubtitleOffset.clamped(value)
        engine.setSoftwareSubtitleDelay(offset)
        session.record.subtitleOffset = offset
        // 长按 Stepper 每 0.1 秒连发一次；内存和引擎立即生效，落盘合并到停手之后。
        offsetSaveTask?.cancel()
        offsetSaveTask = Task { [weak self] in
            guard (try? await Task.sleep(for: Self.offsetSaveDelay)) != nil else { return }
            self?.offsetSaveTask = nil
            self?.session?.store.save()
        }
    }

    func importPickerFailed(_ error: Error) {
        log.error("subtitle picker failed: \(error.localizedDescription, privacy: .public)")
        importError = String(localized: "Can't read the selected file: \(error.localizedDescription)")
    }

    func importSubtitle(from url: URL) async {
        importError = nil
        // 面板在加载完成前禁用了导入；选择器打开期间会话结束（如重试）时才会走到这里。
        guard let session else {
            importError = String(localized: "The video isn't ready yet. Try again after it loads.")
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
            let destination = try Self.placeImport(url, besideVideo: session.file.url)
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
            // 没选上（轨道不在列表里）时不算成功，不给成功触感。
            if select(trackID: trackID) { importSuccesses += 1 }
        } catch {
            log.error("subtitle import failed: \(error, privacy: .public)")
            importError = String(localized: "Couldn't import the subtitle: \(error.localizedDescription)")
        }
    }

    /// 把选中的字幕放到视频旁边并返回它的位置；视频已有内容相同的字幕时直接返回那一份，不再复制。
    static func placeImport(_ url: URL, besideVideo video: URL) throws -> URL {
        let destination = try SubtitleMatcher.importDestination(for: url, video: video)
        if !FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) {
            // shortcut: 在主 actor 上同步复制，文本字幕没问题，几十 MB 的 .sup 也能忍；卡顿时改到 actor 外。
            try FileManager.default.copyItem(at: url, to: destination)
        }
        return destination
    }

    /// `date` 时刻应显示的字幕。引擎的 source time 在两次回调之间插值，再加上用户偏移。
    func activeCues(at date: Date) -> [SubtitleCue] {
        let sourceTime = clock.sourceTime(at: date)
        return engine.subtitleCues.filter {
            SubtitleOffset.isActive(start: $0.startTime, end: $0.endTime, sourceTime: sourceTime, offset: offset)
        }
    }

    // MARK: 引擎观察

    /// `@Published` 在 willSet 时触发，sink 里要用收到的值，不能读 engine 的属性。
    private func subscribe() {
        subscriptions.removeAll()
        engine.$subtitleTracks
            .sink { [weak self] infos in
                guard let self else { return }
                self.tracks = infos.map(Self.item(for:))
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

    // MARK: 映射

    private static func item(for info: TrackInfo) -> TrackItem {
        TrackItem(
            id: info.id,
            key: info.isExternal ? .external(fileName: info.name) : .embedded(streamIndex: info.id),
            title: info.name,
            detail: TrackLabel.subtitleDetail(isExternal: info.isExternal, language: info.language, codec: info.codec),
            isExternal: info.isExternal,
            isBitmap: SubtitleCodec.isBitmap(info.codec),
            isASS: SubtitleCodec.isASS(info.codec)
        )
    }
}
