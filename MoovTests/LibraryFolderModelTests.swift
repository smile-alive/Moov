import Foundation
import SwiftData
import Testing

@testable import Moov

@MainActor
struct LibraryFolderModelTests {
    private func makeStore() throws -> PlaybackStore {
        let container = try ModelContainer(
            for: PlaybackRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return PlaybackStore(container: container)
    }

    private func makeModel(_ directory: URL, _ store: PlaybackStore) -> LibraryFolderModel {
        LibraryFolderModel(
            directory: directory, isRoot: false, store: store, pendingDeletion: PendingDeletion(store: store),
            leaveDirectory: { false }, playing: { nil })
    }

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

    private func addRecord(_ store: PlaybackStore, _ url: URL) {
        let record = store.record(for: VideoFile(url: url))
        record.position = 10
        record.duration = 100
        store.save()
    }

    private func names(_ videos: [LibraryVideo]?) -> [String]? {
        videos?.map(\.file.name).sorted()
    }

    @Test func derivedListsFollowSortHiddenItemsAndSelection() async throws {
        try await withFiles(["b.mkv", "a.mkv"]) { root in
            let store = try makeStore()
            let pending = PendingDeletion(store: store, delay: .seconds(60))
            let model = LibraryFolderModel(
                directory: root, isRoot: false, store: store, pendingDeletion: pending, leaveDirectory: { false },
                playing: { nil })
            await model.reload()

            model.sort = .name
            #expect(model.videos.map(\.file.name) == ["a", "b"])
            let first = try #require(model.videos.first)
            let second = try #require(model.videos.last)

            model.editMode = .active
            model.selection = model.selectable
            await pending.schedule([first.file.url], message: "")
            model.pendingDeletionChanged()
            #expect(model.videos.map(\.file.name) == ["b"])
            #expect(model.selectable == [second.id])
            #expect(model.selection == [second.id])

            pending.undo()
            model.pendingDeletionChanged()
            #expect(model.videos.map(\.file.name) == ["a", "b"])
        }
    }

    @Test func staleLoadDoesNotOverwriteNewerResult() async throws {
        let directory = URL(filePath: "/Library", directoryHint: .isDirectory)
        let store = try makeStore()
        let model = makeModel(directory, store)
        func listing(_ folder: String) -> FolderListing {
            FolderListing(folders: [LibraryFolder(url: directory.appending(path: folder), videoCount: 0)], videos: [])
        }

        let older = model.beginLoad()
        let newer = model.beginLoad()
        await model.finishLoad(.success(listing("New")), generation: newer, leaveDirectory: { false })
        await model.finishLoad(.success(listing("Old")), generation: older, leaveDirectory: { false })
        await model.finishLoad(.failure(CocoaError(.fileReadNoSuchFile)), generation: older) {
            Issue.record("过期的加载不应退回上一层")
            return true
        }

        #expect(model.listing?.folders.map(\.name) == ["New"])
        #expect(model.loadError == nil)
    }

    @Test func failedSearchEnumerationIsRetriedWhenQueryChanges() async throws {
        try await withFiles([]) { root in
            let store = try makeStore()
            let model = makeModel(root.appending(path: "Films"), store)

            await model.applyQuery("x")
            #expect(model.searchError != nil)
            #expect(model.searchPool == nil)

            try touch(root.appending(path: "Films/Clip.mkv"))
            await model.applyQuery("Clip")
            #expect(model.searchError == nil)
            #expect(names(model.searchPool) == ["Clip"])
            #expect(names(model.searchResults) == ["Clip"])
        }
    }

    @Test func partialDeleteForgetsOnlyItemsGoneFromDisk() async throws {
        try await withFiles(["a.mkv", "b.mkv", "c.mkv"]) { root in
            let store = try makeStore()
            let model = makeModel(root, store)
            await model.reload()
            let videos = try #require(model.listing?.videos)
            #expect(videos.map(\.file.name) == ["a", "b", "c"])
            for video in videos { addRecord(store, video.file.url) }
            // 模拟第二个视频在 App 外被删除，让批量删除在中途失败。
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
            let model = makeModel(root, store)
            await model.reload()
            let video = try #require(model.listing?.videos.first)
            addRecord(store, video.file.url)

            await #expect(throws: LibraryError.playing(video.file.url)) {
                try await model.delete([video.file.url], playing: video.file.url)
            }

            #expect(store.existingRecord(for: video.file) != nil)
            #expect(names(model.listing?.videos) == ["a"])
        }
    }

    @Test func deletedRowsDisappearBeforeReload() async throws {
        try await withFiles(["Films/Clip 1.mkv", "Films/Sub/Clip 2.mkv", "Clip 3.mkv", "Clip 4.mkv"]) { root in
            let store = try makeStore()
            let model = makeModel(root, store)
            await model.reload()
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
            #expect(names(model.searchResults) == ["Clip 4"])
            // 父目录已删除，旧路径可能解析出不同的键。按旧路径查询会漏掉残留记录。
            #expect(store.allRecords().isEmpty)
        }
    }

    @Test func renamedRowsAreReplacedInPlaceBeforeReload() async throws {
        try await withFiles(["Films/Clip 1.mkv", "Clip 2.mkv", "Clip 3.mkv"]) { root in
            let store = try makeStore()
            let model = makeModel(root, store)
            await model.reload()
            await model.applyQuery("Clip")
            let listing = try #require(model.listing)
            let folder = try #require(listing.folders.first)
            let video = try #require(listing.videos.first { $0.file.name == "Clip 2" })
            let index = try #require(listing.videos.firstIndex(of: video))
            addRecord(store, video.file.url)

            try await model.rename(video.file.url, to: "Clip 9", playing: nil)
            try await model.rename(folder.url, to: "Shows", playing: nil)

            #expect(model.listing?.videos.count == listing.videos.count)
            let renamed = try #require(model.listing?.videos[index])
            #expect(renamed.file.name == "Clip 9")
            #expect(model.progress(of: renamed) == 0.1)
            #expect(model.listing?.folders.map(\.name) == ["Shows"])
            #expect(names(model.searchPool) == ["Clip 3", "Clip 9"])
        }
    }
}
