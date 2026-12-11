import AetherEngine
import OSLog
import SwiftUI

/// 片库的导航根，包含一个 NavigationStack，子目录和播放页都按值推入。也负责导入和「用 Moov 打开」的拷贝（PRD 4.1）。
struct LibraryView: View {
    let engine: AetherEngine
    let store: PlaybackStore

    @State private var path: [LibraryRoute] = []
    @State private var previews = MediaPreviewLoader()
    @State private var refreshToken = 0
    /// 打开外部文件时如果正在播放别的视频，等旧播放页消失（engine 已 stop）后再推入，免得旧页的 close 停掉新视频。
    @State private var pendingVideo: VideoFile?
    /// 播放页已经出现、还没消失。只看 `path` 不够，因为同一帧里推入又换掉的播放页根本不会出现，也就不会触发消失。
    @State private var isPlayerVisible = false
    /// 进行中的「用 Moov 打开」，key 是文件的 `PlaybackStore.relativePath`，确保同一个文件连着打开两次只复制一份。
    /// 一次 AirDrop 多个视频时系统逐个送来，可能同时有好几个。
    @State private var openings: [String: Task<Void, Never>] = [:]
    /// 进行中的片库「导入」。和打开一样放在这一层，这样离开发起导入的文件夹或被打开替换路径后，进度和「取消」还在。
    @State private var importTask: Task<Void, Never>?
    /// 导入或从片库外复制的进度，0...1；还没收到回报、不复制（Inbox 移入、已在片库里）时为 nil。
    /// shortcut: 同时有几个拷贝时显示最近回报的那个；要分开显示时改成按任务记录。
    @State private var transferProgress: Double?
    @State private var openError: String?
    @State private var importError: String?
    @State private var showsSubtitleImportNote = false
    /// 每成功导入一批加一，只用来触发成功触感。
    @State private var importCompletions = 0
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private static let log = Logger(subsystem: "dev.moov.app", category: "Library")

    private var isTransferring: Bool { importTask != nil || !openings.isEmpty }

    var body: some View {
        // 所有写入都先过滤，第二个播放页根本不会被创建；事后用 onChange 修正来不及，它的 task 可能已经开始加载。
        let stackPath = Binding(get: { path }, set: { path = LibraryRoute.endingAtPlayer($0) })
        NavigationStack(path: stackPath) {
            LibraryFolderView(
                directory: .documentsDirectory, isRoot: true, store: store, previews: previews,
                refreshToken: refreshToken,
                isTransferring: isTransferring, onImport: startImport, path: stackPath
            )
            .navigationDestination(for: LibraryRoute.self) { route in
                switch route {
                case .folder(let url):
                    LibraryFolderView(
                        directory: url, isRoot: false, store: store, previews: previews, refreshToken: refreshToken,
                        isTransferring: isTransferring, onImport: startImport, path: stackPath)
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
        // 导入、打开期间片库不可操作（PRD 4.1），免得复制还没完成就点开了别的视频。
        // 正在播放时不停用，复制完才切到新视频，之前照常看。
        .disabled(isTransferring && !isPlayerVisible)
        // 放在 disabled 之后，片库停用时「取消」仍然可点。导入和打开共用这一张卡片，「取消」取消全部进行中的拷贝。
        .overlay(alignment: isPlayerVisible ? .top : .center) {
            if isTransferring {
                ProgressCard(
                    title: openings.isEmpty ? "Importing…" : "Opening…", progress: transferProgress,
                    onCancel: cancelTransfers
                )
                // 播放页中央是播放控件，卡片放到顶部。横屏顶栏中间是空的；竖屏顶栏两侧的按钮会被卡片盖住，再往下让开。
                // shortcut: 让开的距离按顶栏 44pt 按钮估计，辅助功能字号下顶栏变高仍可能挡住；播放页提供附加内容的位置后改放那里。
                .padding(.top, isPlayerVisible && verticalSizeClass != .compact ? 52 : 0)
            }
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
            Text("Subtitles load automatically when you play the video with the same name.")
        }
        .errorFeedback(for: openError)
        .errorFeedback(for: importError)
        // 正在看视频时不震，导入完成不值得打断观看。
        .sensoryFeedback(.success, trigger: importCompletions) { _, _ in !isPlayerVisible }
        // 订阅放在这里而不是 loader 的 init，因为 @State 的初值会被多次构造，init 里起的任务会泄漏。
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
    }

    /// 播放页在 `onDisappear` 里写入最后的进度，所以片库在这之后才刷新、恢复缩略图任务。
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

    /// 片库「导入」，由文件夹页选好文件后交到这里。导入期间片库停用，不会同时发起第二次。
    private func startImport(_ urls: [URL], into directory: URL) {
        assert(importTask == nil, "片库停用期间不应再发起导入")
        importTask = Task {
            await importFiles(urls, into: directory)
            importTask = nil
        }
    }

    private func importFiles(_ urls: [URL], into directory: URL) async {
        transferProgress = nil
        do {
            let placed = try await ImportRunner.run(onProgress: { transferProgress = $0 }) { report in
                try LibraryFiles.importFiles(urls, into: directory, progress: report)
            }
            if !placed.isEmpty { importCompletions += 1 }
            // 只导入了字幕时列表没有任何变化，告诉用户已经导入、字幕怎么生效。
            if !placed.isEmpty, !placed.contains(where: VideoFile.isVideo) {
                showsSubtitleImportNote = true
            }
        } catch is CancellationError {
            // 用户取消，本批已全部撤回，不算失败。
        } catch {
            // 含后台时间用完被系统中止（`LibraryError.importInterrupted`），回到 App 时看到提示，重新导入。
            importError = error.localizedDescription
        }
        // 所有文件夹页重新读取，因为目标文件夹的内容和上层文件夹的视频数都变了。
        refreshToken += 1
    }

    /// 文件放进片库根目录后直接播放：Inbox 里的移过来，片库外的复制过来，已在片库里的就地播放；
    /// 根目录已有同名同大小的文件时播放那一份（`IncomingFile.place`）。
    private func open(_ url: URL) async {
        transferProgress = nil
        do {
            let placed = try await ImportRunner.run(onProgress: { transferProgress = $0 }) { report in
                try IncomingFile.place(url, progress: report)
            }
            // Inbox 移入不看取消，可能已经完成，文件留在片库里，只是不再播放。
            guard !Task.isCancelled else { return }
            let file = VideoFile(url: placed)
            if isPlayerVisible {
                pendingVideo = file
                path = []
            } else {
                path = [.video(file)]
            }
        } catch is CancellationError {
            // 用户取消，复制了一半的已经清掉，不算失败。
        } catch {
            // 含后台时间用完被系统中止（`LibraryError.importInterrupted`）。
            openError = error.localizedDescription
        }
    }

    private func reject(_ url: URL) async {
        openError = String(localized: "“\(DisplayName.truncated(url.lastPathComponent))” isn't a supported video.")
        do {
            try await OffMain.run { try IncomingFile.discardRejected(url) }
        } catch {
            Self.log.error("couldn't discard rejected inbox file: \(error, privacy: .public)")
        }
    }
}
