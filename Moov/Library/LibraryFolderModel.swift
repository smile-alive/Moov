import Foundation
import OSLog
import Observation
import SwiftUI

@Observable @MainActor final class LibraryFolderModel {
    let directory: URL
    let isRoot: Bool
    private(set) var loadError: String?
    private(set) var searchError: String?

    // 以下输入变化时由 `rebuild()` 重新生成派生列表，列表只在这里计算，不放进 `body`。
    private(set) var listing: FolderListing? { didSet { rebuild() } }
    private(set) var records: [String: PlaybackSnapshot] = [:] { didSet { rebuild() } }
    private(set) var appliedQuery = "" { didSet { rebuild() } }
    private(set) var searchPool: [LibraryVideo]? { didSet { rebuild() } }
    private var resumeEntry: (video: LibraryVideo, snapshot: PlaybackSnapshot)? { didSet { rebuild() } }
    /// `@AppStorage` 不能放进 `@Observable`，由视图在排序变化时写入。
    var sort = LibrarySort.dateAdded { didSet { rebuild() } }

    // 派生列表，已去掉待删项并排好序。
    private(set) var folders: [LibraryFolder] = []
    private(set) var videos: [LibraryVideo] = []
    private(set) var searchResults: [LibraryVideo] = []
    private(set) var continueWatching: (video: LibraryVideo, snapshot: PlaybackSnapshot)?
    private(set) var selectable: Set<URL> = []

    /// 当前显示的文件夹和视频，按界面上的顺序排列。
    var itemOrder: [URL] {
        isSearching ? searchResults.map(\.id) : folders.map(\.id) + videos.map(\.id)
    }

    var editMode = EditMode.inactive
    var selection: Set<URL> = []
    var namePrompt: NamePrompt?
    var moveRequest: MoveRequest?
    var deletion: DeletionRequest?
    var infoVideo: LibraryVideo?
    var errorMessage: String?
    private(set) var busy: LocalizedStringResource?

    @ObservationIgnored private let store: PlaybackStore
    @ObservationIgnored private let pendingDeletion: PendingDeletion
    /// 目录消失时退出本页。播放页仍在栈顶时返回 false，等回到片库再退出。
    @ObservationIgnored private let leaveDirectory: () -> Bool
    /// 直接读导航栈。文件操作在多次 `await` 之后才检查，不能用滞后的镜像值。
    @ObservationIgnored private let playing: () -> URL?
    /// 同一轮加载中的搜索共用一次目录树枚举。
    @ObservationIgnored private var searchEnumeration:
        (generation: Int, task: Task<Result<[LibraryVideo], any Error>, Never>)?
    @ObservationIgnored private var loadGeneration = 0

    private static let log = Logger(subsystem: "dev.moov.app", category: "Library")

    init(
        directory: URL, isRoot: Bool, store: PlaybackStore, pendingDeletion: PendingDeletion,
        leaveDirectory: @escaping () -> Bool, playing: @escaping () -> URL?
    ) {
        self.directory = directory
        self.isRoot = isRoot
        self.store = store
        self.pendingDeletion = pendingDeletion
        self.leaveDirectory = leaveDirectory
        self.playing = playing
    }

    var isSearching: Bool { !appliedQuery.trimmingCharacters(in: .whitespaces).isEmpty }

    var showsEmptyState: Bool {
        !isSearching && loadError == nil && listing != nil && folders.isEmpty && videos.isEmpty
            && continueWatching == nil
    }

    func progress(of video: LibraryVideo) -> Double? {
        guard let record = records[video.relativePath], record.duration > 0, record.position > 0 else { return nil }
        return min(record.position / record.duration, 1)
    }

    /// 待删项由 `PendingDeletion` 持有，不在本模型的观察范围内，变化时由视图通知。
    func pendingDeletionChanged() { rebuild() }

    private func rebuild() {
        let hidden = pendingDeletion.hidden
        let lastPlayed = records.mapValues(\.updatedAt)
        folders = listing?.folders ?? []
        videos = sort.sorted(
            (listing?.videos ?? []).filter { !hidden.contains($0.file.url) }, lastPlayed: lastPlayed)
        if isSearching {
            let query = appliedQuery.trimmingCharacters(in: .whitespaces)
            searchResults = sort.sorted(
                (searchPool ?? []).filter {
                    !hidden.contains($0.file.url) && $0.file.name.localizedStandardContains(query)
                }, lastPlayed: lastPlayed)
        } else {
            searchResults = []
        }
        continueWatching = resumeEntry.flatMap { hidden.contains($0.video.file.url) ? nil : $0 }
        selectable = Set(itemOrder)
        selection = LibrarySelection.pruned(selection, selectable: selectable)
    }

    // MARK: 选择

    var isEditing: Bool { editMode.isEditing }

    var allSelected: Bool { !selectable.isEmpty && selectable.isSubset(of: selection) }

    /// 切换成 nil 绑定时，勾选圈出现不带动画，行内容会瞬间偏移。改为非编辑时丢弃写入，避免返回列表后保留选中底色。
    var listSelection: Set<URL> {
        get { selection }
        set { if isEditing { selection = newValue } }
    }

    /// 提交操作时再清理一次，保证只作用于可见且不嵌套的选项。
    var selectedItems: [URL] { Array(LibrarySelection.pruned(selection, selectable: selectable)) }

    func toggleSelectAll() {
        selection = allSelected ? [] : selectable
    }

    func beginEditing() {
        withAnimation { editMode = .active }
    }

    func endEditing() {
        withAnimation {
            editMode = .inactive
            selection = []
        }
    }

    // MARK: 加载

    func reload() async {
        let generation = beginLoad()
        let directory = directory
        let result: Result<FolderListing, any Error>
        do {
            result = .success(try await OffMain.run { try FolderListing.load(directory) })
        } catch {
            result = .failure(error)
        }
        await finishLoad(result, generation: generation, leaveDirectory: leaveDirectory)
    }

    func beginLoad() -> Int {
        loadGeneration += 1
        return loadGeneration
    }

    func finishLoad(
        _ result: Result<FolderListing, any Error>, generation: Int, leaveDirectory: () -> Bool
    ) async {
        guard generation == loadGeneration else { return }
        switch result {
        case .success(let listing):
            self.listing = listing
            loadError = nil
        case .failure(let error):
            if (error as? CocoaError)?.code == .fileReadNoSuchFile, leaveDirectory() { return }
            listing = nil
            loadError = error.localizedDescription
        }
        records = store.snapshots()
        let next = await continueWatchingVideo()
        guard generation == loadGeneration else { return }
        resumeEntry = next
        // 保留旧结果直到新列表就绪，避免滚动位置丢失。
        if isSearching {
            await fillSearchPool()
        } else {
            searchPool = nil
            searchError = nil
        }
    }

    private func continueWatchingVideo() async -> (video: LibraryVideo, snapshot: PlaybackSnapshot)? {
        guard isRoot, let entry = store.continueWatchingSnapshot() else { return nil }
        if let video = listing?.videos.first(where: { $0.file.url == entry.file.url }) {
            return (video, entry.snapshot)
        }
        let file = entry.file
        guard let video = try? await OffMain.run({ try LibraryVideo(file: file) }) else { return nil }
        return (video, entry.snapshot)
    }

    // MARK: 搜索

    func applyQuery(_ query: String) async {
        if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            if searchPool == nil { await fillSearchPool() }
            guard !Task.isCancelled else { return }
        }
        appliedQuery = query
        await loadSearchPool()
    }

    /// 本次查询失败后不再读盘，换搜索词时再试。
    private func loadSearchPool() async {
        guard isSearching, searchPool == nil, searchError == nil else { return }
        await fillSearchPool()
    }

    private func fillSearchPool() async {
        let generation = loadGeneration
        let task: Task<Result<[LibraryVideo], any Error>, Never>
        if let searchEnumeration, searchEnumeration.generation == generation {
            task = searchEnumeration.task
        } else {
            let directory = directory
            task = Task {
                do {
                    return .success(try await OffMain.run { try FolderListing.allVideos(under: directory) })
                } catch {
                    Self.log.error("search listing failed: \(error, privacy: .public)")
                    return .failure(error)
                }
            }
            searchEnumeration = (generation, task)
        }
        let result = await task.value
        guard generation == loadGeneration else { return }
        switch result {
        case .success(let pool):
            searchPool = pool
            searchError = nil
        case .failure(let error):
            searchPool = nil
            searchError = error.localizedDescription
            if searchEnumeration?.task == task { searchEnumeration = nil }
        }
    }

    // MARK: 文件操作

    func rename(_ url: URL, to name: String, playing: URL?) async throws {
        let (move, video) = try await OffMain.run {
            try LibraryFiles.ensureNotPlaying([url], playing: playing)
            let move = try LibraryFiles.rename(url, to: name)
            return (move, VideoFile.isVideo(move.to) ? try? LibraryVideo(file: VideoFile(url: move.to)) : nil)
        }
        store.moved(from: move.from, to: move.to) { SubtitleTrackKey.afterMove($0, from: move.from, to: move.to) }
        renamed(move, video: video)
    }

    /// 直接替换旧行。先移除再重载会短暂显示空列表。
    private func renamed(_ move: FileMove, video: LibraryVideo?) {
        let folderIndex = listing?.folders.firstIndex { $0.url == move.from }
        let videoCount = listing?.folders.first { $0.url == move.from }?.videoCount
        let videoIndex = listing?.videos.firstIndex { $0.file.url == move.from }
        let poolIndex = searchPool?.firstIndex { $0.file.url == move.from }
        let resume = resumeEntry.flatMap { $0.video.file.url == move.from ? $0.snapshot : nil }
        forget([move.from])
        if let folderIndex, let videoCount {
            listing?.folders.insert(LibraryFolder(url: move.to, videoCount: videoCount), at: folderIndex)
        }
        guard let video else { return }
        if let videoIndex { listing?.videos.insert(video, at: videoIndex) }
        if let poolIndex { searchPool?.insert(video, at: poolIndex) }
        if let resume { resumeEntry = (video, resume) }
    }

    func delete(_ items: [URL], confirmed: LibraryFiles.Counts? = nil, playing: URL?) async throws {
        let gone: [URL]
        var failure: (any Error)?
        do {
            gone = try await OffMain.run {
                try LibraryFiles.ensureNotPlaying(items, playing: playing)
                return try LibraryFiles.delete(items, confirmed: confirmed)
            }
        } catch {
            gone =
                (try? await OffMain.run {
                    items.filter { !FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
                }) ?? []
            failure = error
        }
        store.removed(gone)
        forget(gone)
        if let failure { throw failure }
    }

    /// 重载期间列表仍可点击，先移除失效路径。
    private func forget(_ urls: [URL]) {
        records = store.snapshots()
        if var listing {
            listing.folders = LibrarySelection.removing(urls, from: listing.folders, url: \.url)
            listing.videos = LibrarySelection.removing(urls, from: listing.videos, url: \.file.url)
            self.listing = listing
        }
        searchPool = searchPool.map { LibrarySelection.removing(urls, from: $0, url: \.file.url) }
        if let video = resumeEntry?.video, LibrarySelection.removing(urls, from: [video], url: \.file.url).isEmpty {
            resumeEntry = nil
        }
    }

    // MARK: 发起文件操作

    func requestNewFolder() {
        let location = isRoot ? String(localized: "Library") : DisplayName.truncated(directory.lastPathComponent)
        let directory = directory
        namePrompt = NamePrompt(
            title: "New Folder", message: "Will be created in “\(location)”.", confirmLabel: "Create",
            text: String(localized: "Untitled Folder")
        ) { [weak self] name in
            _ = try await OffMain.run { try LibraryFiles.createFolder(named: name, in: directory) }
            await self?.reload()
        }
    }

    func requestRename(_ url: URL, text: String, fileExtension: String?) {
        namePrompt = NamePrompt(
            title: "Rename", message: fileExtension.map { "The file extension “.\($0)” won't change." },
            confirmLabel: "Rename", text: text
        ) { [weak self] name in
            guard let self else { return }
            // 待删项可能在被改名的文件夹里，先删掉，免得路径失效。
            await pendingDeletion.commit()
            try await rename(url, to: name, playing: playing())
            await reload()
        }
    }

    func requestMove(_ items: [URL]) {
        Task {
            await pendingDeletion.commit()
            moveRequest = MoveRequest(items: items)
        }
    }

    /// 只删视频时可以撤销。文件夹里有什么用户看不到，仍要确认。
    func requestDelete(_ items: [URL], anchor: URL?) {
        let items = LibrarySelection.removingDescendants(items)
        Task {
            // 确认框核对的数量要按上一批删完后的磁盘状态算。
            await pendingDeletion.commit()
            do {
                let counts = try await OffMain.run { try LibraryFiles.counts(for: items) }
                guard playing() == nil else { return }
                guard counts.folders > 0 else {
                    await pendingDeletion.schedule(
                        items, message: PendingDeletion.message(videos: items, subtitles: counts.subtitles))
                    endEditing()
                    return
                }
                deletion = DeletionRequest(
                    items: items, videos: counts.videos, subtitles: counts.subtitles, folders: counts.folders,
                    anchor: anchor)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func confirmDelete(_ request: DeletionRequest) {
        Task {
            busy = "Deleting…"
            do {
                try await delete(request.items, confirmed: request.counts, playing: playing())
                endEditing()
            } catch {
                errorMessage = error.localizedDescription
            }
            busy = nil
            await reload()
        }
    }

    /// 播放页出现时收起所有弹窗，它们不应盖在播放页上。
    func dismissPresentations() {
        deletion = nil
        namePrompt = nil
        moveRequest = nil
        infoVideo = nil
    }
}
