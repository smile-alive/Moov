import AetherEngine
import OSLog
import SwiftUI

struct LibraryView: View {
    let engine: AetherEngine
    let store: PlaybackStore

    @State private var path: [LibraryRoute] = []
    @State private var previews = MediaPreviewLoader()
    @State private var refreshToken = 0
    /// 旧播放页的 `close()` 会停止共享引擎，等它关闭后再播放新视频。
    @State private var pendingVideo: VideoFile?
    /// 同一帧内换掉的播放页不会触发 `onDisappear`，仅凭 `path` 无法判断它是否出现过。
    @State private var isPlayerVisible = false
    @State private var openings: [String: Task<Void, Never>] = [:]
    /// 片库持有导入任务，用户离开目录后仍能取消。
    @State private var importTask: Task<Void, Never>?
    /// 并发拷贝只显示最后收到的进度。需要分别显示时再按任务记录。
    @State private var transferProgress: Double?
    @State private var openError: String?
    @State private var importError: String?
    @State private var showsSubtitleImportNote = false
    @State private var importCompletions = 0
    /// 片库持有待删状态，用户离开目录后仍能按时删除。
    @State private var pendingDeletion: PendingDeletion
    /// 折叠屏内屏横竖都是 regular 尺寸类，按窗口宽高判断竖屏。
    @State private var isPortrait = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    private static let log = Logger(subsystem: "app.moov.Moov", category: "Library")

    init(engine: AetherEngine, store: PlaybackStore) {
        self.engine = engine
        self.store = store
        _pendingDeletion = State(initialValue: PendingDeletion(store: store))
    }

    private var isTransferring: Bool { importTask != nil || !openings.isEmpty }

    var body: some View {
        // 在写入路径前拦截重复播放页，等到 `onChange` 时加载可能已经开始。
        let stackPath = Binding(get: { path }, set: { path = LibraryRoute.endingAtPlayer($0) })
        NavigationStack(path: stackPath) {
            LibraryFolderView(
                directory: .documentsDirectory, isRoot: true, store: store, previews: previews,
                pendingDeletion: pendingDeletion, refreshToken: refreshToken,
                onImport: startImport, path: stackPath
            )
            .navigationDestination(for: LibraryRoute.self) { route in
                switch route {
                case .folder(let url):
                    LibraryFolderView(
                        directory: url, isRoot: false, store: store, previews: previews,
                        pendingDeletion: pendingDeletion, refreshToken: refreshToken,
                        onImport: startImport, path: stackPath)
                case .settings:
                    SettingsView(engine: engine)
                case .subtitleStyle:
                    SubtitleStyleSettingsView()
                case .video(let file):
                    PlayerView(engine: engine, file: file, store: store)
                        .onAppear(perform: playerAppeared)
                        .onDisappear(perform: playerClosed)
                }
            }
        }
        .disabled(isTransferring && !isPlayerVisible)
        // 把取消按钮放在 `disabled` 外，片库停用时仍能取消。
        .overlay(alignment: isPlayerVisible ? .top : .center) {
            if isTransferring {
                ProgressCard(
                    title: openings.isEmpty ? "Importing…" : "Opening…", progress: transferProgress,
                    onCancel: cancelTransfers
                )
                .environment(\.colorScheme, isPlayerVisible ? .dark : colorScheme)
                // 52pt 是避开播放页顶栏的估计值，竖屏大字号时仍可能遮挡。要彻底解决，得让播放页自己摆放这张卡片。
                .padding(.top, isPlayerVisible && isPortrait ? 52 : 0)
            }
        }
        .onGeometryChange(for: Bool.self) {
            $0.size.height > $0.size.width
        } action: {
            isPortrait = $0
        }
        .onOpenURL { url in
            guard VideoFile.isVideo(url) else {
                Task { await reject(url) }
                return
            }
            let key = PlaybackStore.relativePath(for: url)
            guard openings[key] == nil else { return }
            openings[key] = Task {
                await open(url)
                openings[key] = nil
            }
        }
        .alert("Couldn't Open the File", item: $openError) { _ in
        } message: {
            Text($0)
        }
        .alert("Couldn't Complete the Operation", item: $importError) { _ in
        } message: {
            Text($0)
        }
        .alert("Subtitles Imported", isPresented: $showsSubtitleImportNote) {
        } message: {
            Text("Subtitles load automatically with matching videos.")
        }
        .alert("Couldn't Complete the Operation", item: $pendingDeletion.errorMessage) { _ in
        } message: {
            Text($0)
        }
        .errorFeedback(for: openError)
        .errorFeedback(for: importError)
        .errorFeedback(for: pendingDeletion.errorMessage)
        .onChange(of: LibraryRoute.playing(in: path), initial: true) { _, playing in
            pendingDeletion.playing = playing
        }
        .onChange(of: pendingDeletion.commits) { refreshToken += 1 }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { Task { await pendingDeletion.commit() } }
        }
        .sensoryFeedback(.success, trigger: importCompletions) { _, _ in !isPlayerVisible }
        // SwiftUI 可能多次构造 loader，在初始化时订阅会留下多份监听。
        .task {
            previews.setThermalState(ProcessInfo.processInfo.thermalState)
            for await _ in NotificationCenter.default.notifications(
                named: ProcessInfo.thermalStateDidChangeNotification)
            {
                previews.setThermalState(ProcessInfo.processInfo.thermalState)
            }
        }
    }

    private func playerAppeared() {
        isPlayerVisible = true
        previews.pause()
        Task { await pendingDeletion.commit() }
    }

    /// 播放页消失时才写入最终进度，此后才能刷新片库。
    private func playerClosed() {
        isPlayerVisible = false
        refreshToken += 1
        previews.resume()
        if let pendingVideo {
            self.pendingVideo = nil
            path = [.video(pendingVideo)]
        }
    }

    private func cancelTransfers() {
        importTask?.cancel()
        for task in openings.values { task.cancel() }
    }

    private func startImport(_ urls: [URL], into directory: URL) {
        assert(importTask == nil, "片库停用期间不应再发起导入")
        importTask = Task {
            await pendingDeletion.commit()
            await importFiles(urls, into: directory)
            importTask = nil
        }
    }

    private func importFiles(_ urls: [URL], into directory: URL) async {
        transferProgress = nil
        do {
            let placed = try await ImportRunner.run(
                onProgress: { transferProgress = $0 },
                { report in try LibraryFiles.importFiles(urls, into: directory, progress: report) })
            if !placed.isEmpty { importCompletions += 1 }
            if !placed.isEmpty, !placed.contains(where: VideoFile.isVideo) {
                showsSubtitleImportNote = true
            }
        } catch is CancellationError {
            // 用户主动取消，无需报错。
        } catch {
            importError = error.localizedDescription
        }
        refreshToken += 1
    }

    private func open(_ url: URL) async {
        await pendingDeletion.commit()
        transferProgress = nil
        do {
            let placed = try await ImportRunner.run(
                onProgress: { transferProgress = $0 },
                { report in try IncomingFile.place(url, progress: report) })
            // Inbox 文件可能已经移入片库，取消后只阻止自动播放。
            guard !Task.isCancelled else { return }
            let file = VideoFile(url: placed)
            if isPlayerVisible {
                pendingVideo = file
                path = []
            } else {
                path = [.video(file)]
            }
        } catch is CancellationError {
            // 用户主动取消，无需报错。
        } catch {
            openError = error.localizedDescription
        }
    }

    private func reject(_ url: URL) async {
        let name = DisplayName.truncated(url.lastPathComponent)
        openError = String(localized: "“\(name)” isn't a supported video format.")
        do {
            try await OffMain.run { try IncomingFile.discardRejected(url) }
        } catch {
            Self.log.error("couldn't discard rejected inbox file: \(error, privacy: .public)")
        }
    }
}
