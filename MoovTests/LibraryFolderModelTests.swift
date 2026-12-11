import Foundation
import SwiftData
import Testing

@testable import Moov

/// 片库页的加载、搜索和删除清理。文件操作用临时目录里的真实文件，播放记录用内存容器。
@MainActor
struct LibraryFolderModelTests {
    private func makeStore() throws -> PlaybackStore {
        let container = try ModelContainer(
            for: PlaybackRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return PlaybackStore(container: container)
    }

    /// 在新的临时目录里建好 `paths` 对应的文件，把目录交给 `body`，结束后删掉。
    private func withFiles(_ paths: [String], _ body: (URL) async throws -> Void) async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "LibraryFolderModelTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for path in paths { try touch(root.appending(path: path)) }
        try await body(root)
    }

    private func touch(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: url)
    }

    /// 有时长和进度的记录，`snapshots()` 才会给出。
    private func addRecord(_ store: PlaybackStore, _ url: URL) {
        let record = store.record(for: VideoFile(url: url))
        record.position = 10
        record.duration = 100
        store.save()
    }

    private func names(_ videos: [LibraryVideo]?) -> [String]? {
        videos?.map(\.file.name).sorted()
    }

    // MARK: 加载

    @Test func staleLoadDoesNotOverwriteNewerResult() async throws {
        let directory = URL(filePath: "/Library", directoryHint: .isDirectory)
        let store = try makeStore()
        let model = LibraryFolderModel(directory: directory, isRoot: false, store: store)
        func listing(_ folder: String) -> FolderListing {
            FolderListing(folders: [LibraryFolder(url: directory.appending(path: folder), videoCount: 0)], videos: [])
        }

        let older = model.beginLoad()
        let newer = model.beginLoad()
        await model.finishLoad(.success(listing("New")), generation: newer, leaveDirectory: { false })
        await model.finishLoad(.success(listing("Old")), generation: older, leaveDirectory: { false })
        // 过期的失败既不覆盖列表，也不退回上一层。
        await model.finishLoad(.failure(CocoaError(.fileReadNoSuchFile)), generation: older) {
            Issue.record("过期的加载不应退回上一层")
            return true
        }

        #expect(model.listing?.folders.map(\.name) == ["New"])
        #expect(model.loadError == nil)
    }

    // MARK: 搜索

    @Test func failedSearchEnumerationIsRetriedWhenQueryChanges() async throws {
        try await withFiles([]) { root in
            let store = try makeStore()
            let model = LibraryFolderModel(directory: root.appending(path: "Films"), isRoot: false, store: store)

            await model.applyQuery("x")
            #expect(model.searchError != nil)
            #expect(model.searchPool == nil)

            try touch(root.appending(path: "Films/Clip.mkv"))
            await model.applyQuery("Clip")
            #expect(model.searchError == nil)
            #expect(names(model.searchPool) == ["Clip"])
            #expect(names(model.searchResults(sort: .dateAdded)) == ["Clip"])
        }
    }

    // MARK: 删除

    @Test func partialDeleteForgetsOnlyItemsGoneFromDisk() async throws {
        try await withFiles(["a.mkv", "b.mkv", "c.mkv"]) { root in
            let store = try makeStore()
            let model = LibraryFolderModel(directory: root, isRoot: false, store: store)
            await model.reload { false }
            let videos = try #require(model.listing?.videos)
            #expect(videos.map(\.file.name) == ["a", "b", "c"])
            for video in videos { addRecord(store, video.file.url) }
            // b 在 App 外被删。删除进行到 b 时失败，a 已删，c 还在。
            try FileManager.default.removeItem(at: videos[1].file.url)

            await #expect(throws: (any Error).self) { try await model.delete(videos.map(\.file.url), playing: nil) }

            #expect(store.existingRecord(for: videos[0].file) == nil)
            #expect(store.existingRecord(for: videos[1].file) == nil)
            #expect(store.existingRecord(for: videos[2].file) != nil)
            #expect(names(model.listing?.videos) == ["c"])
            #expect(model.progress(of: videos[2]) != nil)
            #expect(model.progress(of: videos[0]) == nil)
        }
    }

    @Test func deleteRefusedForPlayingVideoForgetsNothing() async throws {
        try await withFiles(["a.mkv"]) { root in
            let store = try makeStore()
            let model = LibraryFolderModel(directory: root, isRoot: false, store: store)
            await model.reload { false }
            let video = try #require(model.listing?.videos.first)
            addRecord(store, video.file.url)

            await #expect(throws: LibraryError.playing(video.file.url)) {
                try await model.delete([video.file.url], playing: video.file.url)
            }

            #expect(store.existingRecord(for: video.file) != nil)
            #expect(names(model.listing?.videos) == ["a"])
        }
    }

    /// 不用等重新读取，被删的行和被删文件夹里的行在 `delete` 返回时已经不在列表和搜索池里。
    @Test func deletedRowsDisappearBeforeReload() async throws {
        try await withFiles(["Films/Clip 1.mkv", "Films/Sub/Clip 2.mkv", "Clip 3.mkv", "Clip 4.mkv"]) { root in
            let store = try makeStore()
            let model = LibraryFolderModel(directory: root, isRoot: false, store: store)
            await model.reload { false }
            await model.applyQuery("Clip")
            #expect(names(model.searchPool) == ["Clip 1", "Clip 2", "Clip 3", "Clip 4"])
            let listing = try #require(model.listing)
            let folder = try #require(listing.folders.first)
            let video = try #require(listing.videos.first { $0.file.name == "Clip 3" })
            addRecord(store, root.appending(path: "Films/Clip 1.mkv"))

            try await model.delete([folder.url, video.file.url], playing: nil)

            #expect(model.listing?.folders.isEmpty == true)
            #expect(names(model.listing?.videos) == ["Clip 4"])
            #expect(names(model.searchPool) == ["Clip 4"])
            #expect(names(model.searchResults(sort: .dateAdded)) == ["Clip 4"])
            // 文件夹里的视频的记录随文件夹一起清掉。用 allRecords 而不是按旧路径查，因为父目录已删，旧路径的 key 可能解析得不同。
            #expect(store.allRecords().isEmpty)
        }
    }

    @Test func renamedRowsAreReplacedInPlaceBeforeReload() async throws {
        try await withFiles(["Films/Clip 1.mkv", "Clip 2.mkv", "Clip 3.mkv"]) { root in
            let store = try makeStore()
            let model = LibraryFolderModel(directory: root, isRoot: false, store: store)
            await model.reload { false }
            await model.applyQuery("Clip")
            let listing = try #require(model.listing)
            let folder = try #require(listing.folders.first)
            let video = try #require(listing.videos.first { $0.file.name == "Clip 2" })
            let index = try #require(listing.videos.firstIndex(of: video))
            addRecord(store, video.file.url)

            try await model.rename(video.file.url, to: "Clip 9", playing: nil)
            try await model.rename(folder.url, to: "Shows", playing: nil)

            // 还没重新读取时，行数不变，改名的行留在原位，进度跟到新名字上。
            #expect(model.listing?.videos.count == listing.videos.count)
            let renamed = try #require(model.listing?.videos[index])
            #expect(renamed.file.name == "Clip 9")
            #expect(model.progress(of: renamed) == 0.1)
            #expect(model.listing?.folders.map(\.name) == ["Shows"])
            // 文件夹里的视频路径已变，搜索池里先拿掉，等重新读取。
            #expect(names(model.searchPool) == ["Clip 3", "Clip 9"])
        }
    }
}
