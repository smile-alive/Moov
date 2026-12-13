import Foundation
import OSLog
import Observation

@Observable @MainActor final class LibraryFolderModel {
    let directory: URL
    let isRoot: Bool
    private(set) var listing: FolderListing?
    private(set) var loadError: String?
    private(set) var records: [String: PlaybackSnapshot] = [:]
    private(set) var continueWatching: (video: LibraryVideo, snapshot: PlaybackSnapshot)?
    private(set) var appliedQuery = ""
    private(set) var searchPool: [LibraryVideo]?
    private(set) var searchError: String?

    @ObservationIgnored private let store: PlaybackStore
    /// 同一轮加载中的搜索共用一次目录树枚举。
    @ObservationIgnored private var searchEnumeration:
        (generation: Int, task: Task<Result<[LibraryVideo], any Error>, Never>)?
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
        continueWatching = next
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
        if let video = continueWatching?.video, LibrarySelection.removing(urls, from: [video], url: \.file.url).isEmpty
        {
            continueWatching = nil
        }
    }
}
