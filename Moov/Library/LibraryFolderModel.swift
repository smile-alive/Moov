import Foundation
import OSLog
import Observation

/// 片库一页的数据和规则：读取列表、进度和「继续观看」，全树搜索，删除、改名后的本地清理。
/// 编辑模式、Sheet、Alert、搜索框文字等界面状态留在 `LibraryFolderView`。
@Observable @MainActor final class LibraryFolderModel {
    let directory: URL
    let isRoot: Bool
    private(set) var listing: FolderListing?
    private(set) var loadError: String?
    /// 播放记录的值快照，key 是 `LibraryVideo.relativePath`。不存 SwiftData 对象，因为删除记录后 body 仍可能读到旧值。
    private(set) var records: [String: PlaybackSnapshot] = [:]
    private(set) var continueWatching: (video: LibraryVideo, snapshot: PlaybackSnapshot)?
    /// 实际用来过滤的搜索词，比搜索框晚一个停顿，避免拼音输入法组字时的中间字母让结果来回跳。
    private(set) var appliedQuery = ""
    /// 当前目录及子目录的全部视频，第一次搜索时读取；重新加载时不在搜索就作废，在搜索就换成新枚举的结果。
    private(set) var searchPool: [LibraryVideo]?
    /// 全树枚举失败的说明，和「没有结果」分开显示。
    private(set) var searchError: String?

    @ObservationIgnored private let store: PlaybackStore
    /// 进行中的全树枚举和发起时的 `loadGeneration`。搜索框连续输入时各次加载等同一个结果，不重复枚举。
    @ObservationIgnored private var searchEnumeration:
        (generation: Int, task: Task<Result<[LibraryVideo], any Error>, Never>)?
    /// 每次加载递增。监听、下拉、回前台可能同时触发加载，只采用最后一次的结果。
    @ObservationIgnored private var loadGeneration = 0

    private static let log = Logger(subsystem: "dev.moov.app", category: "Library")

    init(directory: URL, isRoot: Bool, store: PlaybackStore) {
        self.directory = directory
        self.isRoot = isRoot
        self.store = store
    }

    var isSearching: Bool { !appliedQuery.trimmingCharacters(in: .whitespaces).isEmpty }

    func searchResults(sort: LibrarySort) -> [LibraryVideo] {
        let query = appliedQuery.trimmingCharacters(in: .whitespaces)
        return sort.sorted(
            (searchPool ?? []).filter { $0.file.name.localizedStandardContains(query) }, lastPlayed: lastPlayed)
    }

    var lastPlayed: [String: Date] { records.mapValues(\.updatedAt) }

    func progress(of video: LibraryVideo) -> Double? {
        guard let record = records[video.relativePath], record.duration > 0, record.position > 0 else { return nil }
        return min(record.position / record.duration, 1)
    }

    // MARK: 加载

    /// 重新读取列表、进度和「继续观看」，搜索中还重新枚举全树。
    /// `leaveDirectory` 在这一层文件夹已不存在时调用，返回 true 表示已经退回上一层，这次加载到此为止。
    func reload(leaveDirectory: () -> Bool) async {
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

    /// `reload` 拆成 `beginLoad` 和 `finishLoad` 两段，测试才能决定两代加载完成的先后。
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
        // 记录在后台读取之后才取，因为从播放页返回时，最后的进度在播放页消失时才写入。
        records = store.snapshots()
        let next = await continueWatchingVideo()
        guard generation == loadGeneration else { return }
        continueWatching = next
        // 搜索中不先清空，枚举完再整体替换，结果列表不闪空白、不丢滚动位置。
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

    /// 换上搜索框停顿后的词。非空时先读好全树再切到结果，第一次搜索不闪一帧空白；
    /// 读的过程中搜索词又变了（调用方的任务被取消）就不再切换。
    func applyQuery(_ query: String) async {
        if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            if searchPool == nil { await fillSearchPool() }
            guard !Task.isCancelled else { return }
        }
        appliedQuery = query
        await loadSearchPool()
    }

    /// 刚失败过就不再枚举。`applyQuery` 里紧接着失败的那次会调用到这里，换了搜索词时才重试。
    private func loadSearchPool() async {
        guard isSearching, searchPool == nil, searchError == nil else { return }
        await fillSearchPool()
    }

    /// 按当前的 `loadGeneration` 枚举一次全树，同一代的调用共用进行中的枚举；之后又开始了新的加载就丢弃结果。
    /// 失败的枚举不留给后来的调用共用，换搜索词时重新枚举。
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

    /// 视频只改不含扩展名的部分，名下字幕跟着改。之后由调用方重新读取。
    func rename(_ url: URL, to name: String, playing: URL?) async throws {
        let (move, video) = try await OffMain.run {
            try LibraryFiles.ensureNotPlaying([url], playing: playing)
            let move = try LibraryFiles.rename(url, to: name)
            return (move, VideoFile.isVideo(move.to) ? try? LibraryVideo(file: VideoFile(url: move.to)) : nil)
        }
        store.moved(from: move.from, to: move.to) { SubtitleTrackKey.afterMove($0, from: move.from, to: move.to) }
        renamed(move, video: video)
    }

    /// 改名后不等重新读取，把旧行原地换成新名字的行。旧行点了会进入文件不存在的播放页，
    /// 只摘掉又会在重新读取期间闪一下空状态。改名的是文件夹时，里面的视频等重新读取。
    private func renamed(_ move: FileMove, video: LibraryVideo?) {
        let folderIndex = listing?.folders.firstIndex { $0.url == move.from }
        let videoCount = listing?.folders.first { $0.url == move.from }?.videoCount
        let videoIndex = listing?.videos.firstIndex { $0.file.url == move.from }
        let poolIndex = searchPool?.firstIndex { $0.file.url == move.from }
        let resume = continueWatching.flatMap { $0.video.file.url == move.from ? $0.snapshot : nil }
        forget([move.from])
        if let folderIndex, let videoCount {
            listing?.folders.insert(LibraryFolder(url: move.to, videoCount: videoCount), at: folderIndex)
        }
        guard let video else { return }
        if let videoIndex { listing?.videos.insert(video, at: videoIndex) }
        if let poolIndex { searchPool?.insert(video, at: poolIndex) }
        if let resume { continueWatching = (video, resume) }
    }

    /// 删除后清掉已不在磁盘上的项的播放记录和行；中途失败时清理完再抛出原来的错误。之后由调用方重新读取。
    func delete(_ items: [URL], playing: URL?) async throws {
        let gone: [URL]
        var failure: (any Error)?
        do {
            gone = try await OffMain.run {
                try LibraryFiles.ensureNotPlaying(items, playing: playing)
                return try LibraryFiles.delete(items)
            }
        } catch {
            // 中途失败时前面的项已经删掉了，按磁盘现状清掉它们的记录，免得同名文件以后接上旧进度。
            gone =
                (try? await OffMain.run {
                    items.filter { !FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
                }) ?? []
            failure = error
        }
        for url in gone { store.removed(url) }
        forget(gone)
        if let failure { throw failure }
    }

    /// 删除、改名后不等重新读取，先从列表、搜索结果和「继续观看」里拿掉已不在原处的项，并按 store 刷新进度。
    /// 重新读取（搜索时要枚举全树）期间这些行还能被点开，点了会进入文件不存在的播放页。
    private func forget(_ urls: [URL]) {
        records = store.snapshots()
        if var listing {
            listing.folders = LibrarySelection.removing(urls, from: listing.folders, url: \.url)
            listing.videos = LibrarySelection.removing(urls, from: listing.videos, url: \.file.url)
            self.listing = listing
        }
        searchPool = searchPool.map { LibrarySelection.removing(urls, from: $0, url: \.file.url) }
        if let video = continueWatching?.video, LibrarySelection.removing(urls, from: [video], url: \.file.url).isEmpty
        {
            continueWatching = nil
        }
    }
}
