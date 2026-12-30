import Foundation
import SwiftData
import SwiftUI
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
            await model.pendingDeletionChanged()
            #expect(model.videos.map(\.file.name) == ["b"])
            #expect(model.selectable == [second.id])
            #expect(model.selection == [second.id])

            pending.undo()
            await model.pendingDeletionChanged()
            #expect(model.videos.map(\.file.name) == ["a", "b"])
        }
    }

    @Test func continueWatchingMovesToNextVideoWhileDeletionIsPending() async throws {
        try await withFiles(["older.mkv", "newer.mkv"]) { root in
            let container = try ModelContainer(
                for: PlaybackRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            let store = PlaybackStore(container: container, documents: root)
            addRecord(store, root.appending(path: "older.mkv"))
            addRecord(store, root.appending(path: "newer.mkv"))
            let pending = PendingDeletion(store: store, delay: .seconds(60))
            let model = LibraryFolderModel(
                directory: root, isRoot: true, store: store, pendingDeletion: pending, leaveDirectory: { false },
                playing: { nil })
            await model.reload()
            let newer = try #require(model.continueWatching?.video.file)
            #expect(newer.name == "newer")

            await pending.schedule([newer.url], message: "")
            await model.reload()
            #expect(model.videos.count == 2)
            #expect(model.continueWatching?.video.file.name == "newer")
            await model.pendingDeletionChanged()
            #expect(model.videos.map(\.file.name) == ["older"])
            #expect(model.continueWatching?.video.file.name == "older")

            pending.undo()
            await model.pendingDeletionChanged()
            #expect(model.continueWatching?.video.file.name == "newer")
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

    @Test func pendingFolderHidesEverythingInside() async throws {
        let paths = ["Films/Clip 1.mkv", "Films/Sub/Clip 2.mkv", "Films 2/Clip 3.mkv", "Clip 4.mkv", "Clip 5.mkv"]
        try await withFiles(paths) { root in
            let container = try ModelContainer(
                for: PlaybackRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            let store = PlaybackStore(container: container, documents: root)
            addRecord(store, root.appending(path: "Clip 5.mkv"))
            addRecord(store, root.appending(path: "Films/Sub/Clip 2.mkv"))
            let pending = PendingDeletion(store: store, delay: .seconds(60))
            let model = LibraryFolderModel(
                directory: root, isRoot: true, store: store, pendingDeletion: pending, leaveDirectory: { false },
                playing: { nil })
            await model.reload()
            #expect(model.continueWatching?.video.file.name == "Clip 2")
            let folder = try #require(model.folders.first { $0.name == "Films" })
            let video = try #require(model.videos.first { $0.file.name == "Clip 4" })

            await pending.schedule([folder.url, video.file.url], message: "")
            await model.pendingDeletionChanged()
            #expect(model.folders.map(\.name) == ["Films 2"])
            #expect(names(model.videos) == ["Clip 5"])
            #expect(model.continueWatching?.video.file.name == "Clip 5")
            await model.applyQuery("Clip")
            #expect(names(model.searchResults) == ["Clip 3", "Clip 5"])

            pending.undo()
            await model.pendingDeletionChanged()
            #expect(names(model.searchResults) == ["Clip 1", "Clip 2", "Clip 3", "Clip 4", "Clip 5"])
            #expect(model.continueWatching?.video.file.name == "Clip 2")
        }
    }

    @Test func newFolderCanReuseTheNameOfADeletedOne() async throws {
        try await withFiles(["Films/a.mkv"]) { root in
            let store = try makeStore()
            let pending = PendingDeletion(store: store, delay: .seconds(60))
            let model = LibraryFolderModel(
                directory: root, isRoot: false, store: store, pendingDeletion: pending, leaveDirectory: { false },
                playing: { nil })
            await model.reload()
            await pending.schedule([try #require(model.folders.first).url], message: "")
            await model.pendingDeletionChanged()

            model.requestNewFolder()
            try await #require(model.namePrompt).commit("Films")

            #expect(model.folders.map(\.name) == ["Films"])
            #expect(model.folders.first?.videoCount == 0)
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
