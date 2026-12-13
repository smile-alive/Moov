import Foundation
import SwiftData
import Testing

@testable import Moov

@MainActor
struct PlaybackStoreTests {
    private let documents = URL(filePath: "/app/Documents", directoryHint: .isDirectory)

    @Test func keysFilesRelativeToDocuments() {
        let url = documents.appending(path: "Films/Movie.mkv")
        #expect(PlaybackStore.relativePath(for: url, documents: documents) == "Films/Movie.mkv")
    }

    @Test func keepsFullPathOutsideDocuments() {
        let url = URL(filePath: "/elsewhere/Movie.mkv")
        #expect(PlaybackStore.relativePath(for: url, documents: documents) == "/elsewhere/Movie.mkv")
    }

    @Test func recordIsFetchedOrInsertedOnce() throws {
        let container = try ModelContainer(
            for: PlaybackRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let store = PlaybackStore(container: container)
        let file = VideoFile(url: URL.documentsDirectory.appending(path: "Movie.mkv"))

        let first = store.record(for: file)
        first.position = 42
        store.save()
        let second = store.record(for: file)

        #expect(second.relativePath == "Movie.mkv")
        #expect(second.position == 42)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<PlaybackRecord>()) == 1)
    }

    // MARK: 文件管理后的同步
    // 以下测试使用临时目录里的真实文件，除注明外 key 是完整路径。

    private func makeStore(documents: URL = .documentsDirectory) throws -> (PlaybackStore, ModelContainer) {
        let container = try ModelContainer(
            for: PlaybackRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return (PlaybackStore(container: container, documents: documents), container)
    }

    /// 在新的临时目录里建好 `paths`，以 "/" 结尾的建为文件夹，把目录交给 `body`，结束后删掉。
    private func withFiles(_ paths: [String], _ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "PlaybackStoreTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        for path in paths {
            let url = root.appending(path: path)
            if path.hasSuffix("/") {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            } else {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data().write(to: url)
            }
        }
        try body(root)
    }

    @discardableResult
    private func addRecord(
        _ store: PlaybackStore, _ url: URL, position: Double = 0, duration: Double = 0,
        subtitleKey: String? = nil, updatedAt: Date = .now
    ) -> PlaybackRecord {
        let record = store.record(for: VideoFile(url: url))
        record.position = position
        record.duration = duration
        record.subtitleKey = subtitleKey
        record.updatedAt = updatedAt
        store.save()
        return record
    }

    /// 和片库调用点一样，把字幕改名规则交给 store。
    private func syncMove(_ store: PlaybackStore, from: URL, to: URL) {
        store.moved(from: from, to: to) { SubtitleTrackKey.afterMove($0, from: from, to: to) }
    }

    private func paths(_ store: PlaybackStore, under root: URL) -> [String] {
        let prefix = PlaybackStore.relativePath(for: root) + "/"
        return store.allRecords().map { String($0.relativePath.dropFirst(prefix.count)) }.sorted()
    }

    @Test func existingRecordDoesNotInsert() throws {
        let (store, container) = try makeStore()
        #expect(store.existingRecord(for: VideoFile(url: URL.documentsDirectory.appending(path: "Movie.mkv"))) == nil)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<PlaybackRecord>()) == 0)
    }

    @Test func renamedVideoKeepsItsRecordAndSubtitleChoice() throws {
        try withFiles(["Movie.mkv", "Movie.zh.srt"]) { root in
            let (store, _) = try makeStore()
            addRecord(store, root.appending(path: "Movie.mkv"), position: 42, subtitleKey: "external:Movie.zh.srt")

            let move = try LibraryFiles.rename(root.appending(path: "Movie.mkv"), to: "New")
            syncMove(store, from: move.from, to: move.to)

            let record = try #require(store.existingRecord(for: VideoFile(url: move.to)))
            #expect(record.position == 42)
            #expect(record.subtitleKey == "external:New.zh.srt")
            #expect(store.existingRecord(for: VideoFile(url: move.from)) == nil)
        }
    }

    @Test func keepBothMoveRenamesTheSubtitleChoice() throws {
        try withFiles(["Movie.mkv", "Movie.zh.srt", "Films/Movie.mkv"]) { root in
            let (store, _) = try makeStore()
            addRecord(store, root.appending(path: "Movie.mkv"), position: 42, subtitleKey: "external:Movie.zh.srt")
            addRecord(store, root.appending(path: "Films/Movie.mkv"), position: 7, subtitleKey: "embedded:2")

            let moves = try LibraryFiles.move(
                [root.appending(path: "Movie.mkv")], to: root.appending(path: "Films"), onConflict: .keepBoth)
            for move in moves { syncMove(store, from: move.from, to: move.to) }

            #expect(paths(store, under: root) == ["Films/Movie 2.mkv", "Films/Movie.mkv"])
            let moved = try #require(
                store.existingRecord(for: VideoFile(url: root.appending(path: "Films/Movie 2.mkv"))))
            #expect(moved.subtitleKey == "external:Movie 2.zh.srt")
            #expect(
                store.existingRecord(for: VideoFile(url: root.appending(path: "Films/Movie.mkv")))?.subtitleKey
                    == "embedded:2")
        }
    }

    @Test func renamedFolderMovesRecordsByPrefix() throws {
        try withFiles(["Films/a.mkv", "Films/Sub/b.mkv", "Films 2/c.mkv"]) { root in
            let (store, _) = try makeStore()
            for path in ["Films/a.mkv", "Films/Sub/b.mkv", "Films 2/c.mkv"] {
                addRecord(store, root.appending(path: path), subtitleKey: "external:a.srt")
            }

            let move = try LibraryFiles.rename(root.appending(path: "Films"), to: "Movies")
            syncMove(store, from: move.from, to: move.to)

            #expect(paths(store, under: root) == ["Films 2/c.mkv", "Movies/Sub/b.mkv", "Movies/a.mkv"])
            #expect(store.allRecords().allSatisfy { $0.subtitleKey == "external:a.srt" })
        }
    }

    @Test func movingOntoAStaleRecordReplacesIt() throws {
        try withFiles(["A.mkv"]) { root in
            let (store, container) = try makeStore()
            addRecord(store, root.appending(path: "A.mkv"), position: 10)
            addRecord(store, root.appending(path: "B.mkv"), position: 99)

            let move = try LibraryFiles.rename(root.appending(path: "A.mkv"), to: "B")
            syncMove(store, from: move.from, to: move.to)

            #expect(try container.mainContext.fetchCount(FetchDescriptor<PlaybackRecord>()) == 1)
            #expect(store.existingRecord(for: VideoFile(url: move.to))?.position == 10)
        }
    }

    @Test func movingAnUnplayedVideoOntoAStaleRecordDropsIt() throws {
        try withFiles(["A.mkv"]) { root in
            let (store, container) = try makeStore()
            addRecord(store, root.appending(path: "B.mkv"), position: 99, subtitleKey: "external:B.srt")

            let move = try LibraryFiles.rename(root.appending(path: "A.mkv"), to: "B")
            syncMove(store, from: move.from, to: move.to)

            #expect(try container.mainContext.fetchCount(FetchDescriptor<PlaybackRecord>()) == 0)
        }
    }

    @Test func batchMoveCarriesRecordsAndDropsStaleOnesUnderTheTargets() throws {
        try withFiles(["a.mkv", "Films/b.mkv", "Films/c.mkv", "Archive/"]) { root in
            let (store, _) = try makeStore()
            addRecord(store, root.appending(path: "a.mkv"), position: 1, subtitleKey: "external:a.zh.srt")
            addRecord(store, root.appending(path: "Films/b.mkv"), position: 2)
            addRecord(store, root.appending(path: "Archive/Films/c.mkv"), position: 99)

            let moves = try LibraryFiles.move(
                [root.appending(path: "a.mkv"), root.appending(path: "Films")], to: root.appending(path: "Archive"),
                onConflict: .fail)
            store.moved(moves) { SubtitleTrackKey.afterMove($0, from: $1.from, to: $1.to) }

            #expect(paths(store, under: root) == ["Archive/Films/b.mkv", "Archive/a.mkv"])
            #expect(store.existingRecord(for: VideoFile(url: root.appending(path: "Archive/a.mkv")))?.position == 1)
        }
    }

    /// 面对 `/var` 与 `/private/var` 那样的 symlink，文件移走后，旧 URL 算出的 key 必须和移动前一样。
    @Test func keyIsStableThroughASymlinkAfterTheFileIsGone() throws {
        try withFiles(["real/Movie.mkv"]) { root in
            let alias = root.appending(path: "alias")
            try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: root.appending(path: "real"))
            let old = alias.appending(path: "Movie.mkv")
            let new = alias.appending(path: "New.mkv")
            let (store, _) = try makeStore()
            addRecord(store, old, position: 7)
            let keyBefore = PlaybackStore.relativePath(for: old)

            try FileManager.default.moveItem(at: old, to: new)
            #expect(PlaybackStore.relativePath(for: old) == keyBefore)
            syncMove(store, from: old, to: new)

            #expect(store.existingRecord(for: VideoFile(url: new))?.position == 7)
            #expect(store.existingRecord(for: VideoFile(url: root.appending(path: "real/New.mkv")))?.position == 7)
        }
    }

    @Test func removedDeletesFileAndFolderRecords() throws {
        try withFiles(["Films/a.mkv", "Films/Sub/b.mkv", "Films 2/c.mkv", "Movie.mkv"]) { root in
            let (store, _) = try makeStore()
            for path in ["Films/a.mkv", "Films/Sub/b.mkv", "Films 2/c.mkv", "Movie.mkv"] {
                addRecord(store, root.appending(path: path))
            }

            store.removed(try LibraryFiles.delete([root.appending(path: "Films")]))
            #expect(paths(store, under: root) == ["Films 2/c.mkv", "Movie.mkv"])

            store.removed(try LibraryFiles.delete([root.appending(path: "Movie.mkv")]))
            #expect(paths(store, under: root) == ["Films 2/c.mkv"])
        }
    }

    @Test func continueWatchingPicksTheLatestUnfinishedExistingVideo() throws {
        try withFiles(["Finished.mkv", "Fresh.mkv", "Older.mkv", "Oldest.mkv", "Unknown.mkv"]) { root in
            let (store, _) = try makeStore()
            let now = Date.now
            addRecord(store, root.appending(path: "Finished.mkv"), position: 580, duration: 600, updatedAt: now)
            addRecord(store, root.appending(path: "Fresh.mkv"), position: 0, duration: 600, updatedAt: now - 1)
            addRecord(store, root.appending(path: "Missing.mkv"), position: 100, duration: 600, updatedAt: now - 2)
            addRecord(store, root.appending(path: "Unknown.mkv"), position: 100, duration: 0, updatedAt: now - 3)
            addRecord(store, root.appending(path: "Older.mkv"), position: 100, duration: 600, updatedAt: now - 4)
            addRecord(store, root.appending(path: "Oldest.mkv"), position: 200, duration: 600, updatedAt: now - 5)

            #expect(store.continueWatchingSnapshot()?.file.url.lastPathComponent == "Older.mkv")

            store.removed([root.appending(path: "Older.mkv"), root.appending(path: "Oldest.mkv")])
            #expect(store.continueWatchingSnapshot()?.file == nil)
        }
    }

    /// 生产环境的 key 是 `documents` 下的相对路径，同步和「继续观看」都要按相对路径工作。
    @Test func syncWorksWithRelativeKeys() throws {
        try withFiles(["Films/a.mkv", "Films/a.zh.srt", "b.mkv"]) { root in
            let (store, _) = try makeStore(documents: root)
            addRecord(
                store, root.appending(path: "Films/a.mkv"), position: 100, duration: 600,
                subtitleKey: "external:a.zh.srt", updatedAt: .now)
            addRecord(store, root.appending(path: "b.mkv"), position: 100, duration: 600, updatedAt: .now - 1)
            #expect(store.allRecords().map(\.relativePath) == ["Films/a.mkv", "b.mkv"])

            let move = try LibraryFiles.rename(root.appending(path: "Films/a.mkv"), to: "New")
            syncMove(store, from: move.from, to: move.to)
            let folder = try LibraryFiles.rename(root.appending(path: "Films"), to: "Movies")
            syncMove(store, from: folder.from, to: folder.to)

            #expect(store.allRecords().map(\.relativePath) == ["Movies/New.mkv", "b.mkv"])
            #expect(store.allRecords().first?.subtitleKey == "external:New.zh.srt")
            #expect(store.continueWatchingSnapshot()?.file.url == root.appending(path: "Movies/New.mkv"))

            store.removed(try LibraryFiles.delete([root.appending(path: "Movies")]))
            #expect(store.allRecords().map(\.relativePath) == ["b.mkv"])
            #expect(store.continueWatchingSnapshot()?.file.url == root.appending(path: "b.mkv"))
        }
    }

    /// 设备上 Documents 在 `/var` 下，系统送来的 URL 可能以 `/private/var` 开头，反过来也一样。
    /// documents 本身经过 symlink 时 key 仍然是相对路径。
    @Test func documentsBehindASymlinkStillGiveRelativeKeys() throws {
        try withFiles(["real/Films/a.mkv"]) { root in
            let real = root.appending(path: "real")
            let alias = root.appending(path: "alias")
            try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: real)
            #expect(
                PlaybackStore.relativePath(for: real.appending(path: "Films/a.mkv"), documents: alias) == "Films/a.mkv")
            #expect(
                PlaybackStore.relativePath(for: alias.appending(path: "Films/a.mkv"), documents: real) == "Films/a.mkv")
        }
    }

    /// 播放器一打开就插入记录；打不开或加载中就退出的视频没写过 duration，不能排进「最近播放」。
    @Test func openedButNeverLoadedIsNotInSnapshots() throws {
        try withFiles(["Broken.mkv", "Played.mkv"]) { root in
            let (store, _) = try makeStore()
            let broken = root.appending(path: "Broken.mkv")
            let played = root.appending(path: "Played.mkv")
            addRecord(store, played, position: 100, duration: 600, updatedAt: .now - 10)
            _ = store.record(for: VideoFile(url: broken))

            let snapshots = store.snapshots()
            #expect(snapshots[PlaybackStore.relativePath(for: broken)] == nil)
            #expect(snapshots[PlaybackStore.relativePath(for: played)]?.position == 100)
        }
    }

    @Test func allRecordsAreNewestFirst() throws {
        let (store, _) = try makeStore()
        let now = Date.now
        for (name, age) in [("b.mkv", 2.0), ("a.mkv", 1.0), ("c.mkv", 3.0)] {
            addRecord(store, URL.documentsDirectory.appending(path: name), updatedAt: now - age)
        }
        #expect(store.allRecords().map(\.relativePath) == ["a.mkv", "b.mkv", "c.mkv"])
    }

    /// 与续播采用同一条规则，看了不到 5 秒的从头播放，不进「继续观看」；剩余正好 30 秒仍算没看完。
    @Test func continueWatchingFollowsResumePolicy() throws {
        try withFiles(["Barely.mkv", "Edge.mkv"]) { root in
            let (store, _) = try makeStore()
            addRecord(store, root.appending(path: "Barely.mkv"), position: 3, duration: 600, updatedAt: .now)
            addRecord(store, root.appending(path: "Edge.mkv"), position: 570, duration: 600, updatedAt: .now - 1)

            #expect(store.continueWatchingSnapshot()?.file.url.lastPathComponent == "Edge.mkv")
        }
    }

    // MARK: 文件大小校验

    @Test func sizeRuleKeepsRecordsWithoutASize() {
        #expect(PlaybackStore.isSameFile(recordedSize: nil, currentSize: 5))
        #expect(PlaybackStore.isSameFile(recordedSize: 5, currentSize: nil))
        #expect(PlaybackStore.isSameFile(recordedSize: 5, currentSize: 5))
        #expect(!PlaybackStore.isSameFile(recordedSize: 5, currentSize: 6))
    }

    /// 同一路径换成了另一个文件时，不进「继续观看」和快照，再打开时进度和字幕选择清零。
    @Test func replacedFileStartsOver() throws {
        try withFiles(["Movie.mkv"]) { root in
            let (store, _) = try makeStore()
            let url = root.appending(path: "Movie.mkv")
            let key = PlaybackStore.relativePath(for: url)
            let record = addRecord(store, url, position: 100, duration: 600, subtitleKey: "embedded:2")
            record.subtitleOffset = 1.5
            store.save()
            #expect(record.fileSize == 0)
            #expect(store.continueWatchingSnapshot()?.snapshot.position == 100)
            #expect(store.snapshots()[key]?.duration == 600)

            try Data(count: 10).write(to: url)
            #expect(store.continueWatchingSnapshot()?.file == nil)
            #expect(store.snapshots()[key] == nil)

            let reopened = store.record(for: VideoFile(url: url))
            #expect(reopened.position == 0)
            #expect(reopened.duration == 0)
            #expect(reopened.subtitleKey == nil)
            #expect(reopened.subtitleOffset == 0)
            #expect(reopened.fileSize == 10)
        }
    }

    /// 加字段之前写下的记录没有大小，照常沿用，再打开时补上大小。
    @Test func recordsWithoutASizeAreKept() throws {
        try withFiles(["Movie.mkv"]) { root in
            let (store, _) = try makeStore()
            let url = root.appending(path: "Movie.mkv")
            let record = addRecord(store, url, position: 100, duration: 600, subtitleKey: "embedded:2")
            record.fileSize = nil
            store.save()
            try Data(count: 10).write(to: url)

            #expect(store.continueWatchingSnapshot()?.file.url.lastPathComponent == "Movie.mkv")
            #expect(store.snapshots()[PlaybackStore.relativePath(for: url)]?.position == 100)
            let reopened = store.record(for: VideoFile(url: url))
            #expect(reopened.position == 100)
            #expect(reopened.subtitleKey == "embedded:2")
            #expect(reopened.fileSize == 10)
        }
    }
}
