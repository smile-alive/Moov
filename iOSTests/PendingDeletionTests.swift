import Foundation
import SwiftData
import Testing

@testable import Moov

@MainActor
struct PendingDeletionTests {
    private func makeStore() throws -> PlaybackStore {
        let container = try ModelContainer(
            for: PlaybackRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return PlaybackStore(container: container)
    }

    private func withFiles(_ paths: [String], _ body: (URL) async throws -> Void) async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "PendingDeletionTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        for path in paths {
            let url = root.appending(path: path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: url)
        }
        try await body(root)
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    private func addRecord(_ store: PlaybackStore, _ url: URL) {
        let record = store.record(for: VideoFile(url: url))
        record.position = 10
        record.duration = 100
        store.save()
    }

    @Test func undoKeepsFilesSubtitlesAndRecord() async throws {
        try await withFiles(["a.mkv", "a.srt"]) { root in
            let store = try makeStore()
            let video = root.appending(path: "a.mkv")
            addRecord(store, video)
            let pending = PendingDeletion(store: store, delay: .seconds(60))

            await pending.schedule([video], message: "")
            #expect(pending.hidden == [video])
            pending.undo()

            #expect(pending.batch == nil)
            #expect(pending.hidden.isEmpty)
            #expect(exists(video))
            #expect(exists(root.appending(path: "a.srt")))
            #expect(store.snapshots().count == 1)
        }
    }

    @Test func commitDeletesSubtitlesAndRecord() async throws {
        try await withFiles(["a.mkv", "a.srt", "b.mkv"]) { root in
            let store = try makeStore()
            let video = root.appending(path: "a.mkv")
            addRecord(store, video)
            let pending = PendingDeletion(store: store, delay: .seconds(60))

            await pending.schedule([video], message: "")
            await pending.commit()

            #expect(pending.batch == nil)
            #expect(!exists(video))
            #expect(!exists(root.appending(path: "a.srt")))
            #expect(exists(root.appending(path: "b.mkv")))
            #expect(store.snapshots().isEmpty)
            #expect(pending.commits == 1)
        }
    }

    @Test func folderKeepsItsContentsUntilCommit() async throws {
        try await withFiles(["Films/a.mkv", "Films/Sub/b.mkv", "c.mkv"]) { root in
            let store = try makeStore()
            let folder = root.appending(path: "Films", directoryHint: .isDirectory)
            addRecord(store, root.appending(path: "Films/a.mkv"))
            addRecord(store, root.appending(path: "Films/Sub/b.mkv"))
            let pending = PendingDeletion(store: store, delay: .seconds(60))

            await pending.schedule([folder], message: "")
            pending.undo()
            #expect(exists(root.appending(path: "Films/Sub/b.mkv")))
            #expect(store.allRecords().count == 2)

            await pending.schedule([folder], message: "")
            await pending.commit()
            #expect(!exists(folder))
            #expect(exists(root.appending(path: "c.mkv")))
            // 父目录已删除，旧路径可能解析出不同的键。按旧路径查询会漏掉残留记录。
            #expect(store.allRecords().isEmpty)
        }
    }

    @Test func partialDeleteForgetsOnlyItemsGoneFromDisk() async throws {
        try await withFiles(["a.mkv", "b.mkv", "c.mkv"]) { root in
            let store = try makeStore()
            let videos = ["a.mkv", "b.mkv", "c.mkv"].map { root.appending(path: $0) }
            for video in videos { addRecord(store, video) }
            // 模拟第二个视频在 App 外被删除，让批量删除在中途失败。
            try FileManager.default.removeItem(at: videos[1])
            let pending = PendingDeletion(store: store, delay: .seconds(60))

            await pending.schedule(videos, message: "")
            await pending.commit()

            #expect(pending.errorMessage != nil)
            #expect(pending.hidden == [videos[0], videos[1]])
            #expect(store.existingRecord(for: VideoFile(url: videos[0])) == nil)
            #expect(store.existingRecord(for: VideoFile(url: videos[1])) == nil)
            #expect(store.existingRecord(for: VideoFile(url: videos[2])) != nil)
        }
    }

    @Test func timeoutCommits() async throws {
        try await withFiles(["a.mkv"]) { root in
            let video = root.appending(path: "a.mkv")
            let pending = PendingDeletion(store: try makeStore(), delay: .milliseconds(10))

            await pending.schedule([video], message: "")
            for _ in 0..<200 where pending.commits == 0 { try await Task.sleep(for: .milliseconds(10)) }

            #expect(pending.commits == 1)
            #expect(!exists(video))
        }
    }

    @Test func nextDeletionCommitsThePreviousOne() async throws {
        try await withFiles(["a.mkv", "b.mkv"]) { root in
            let first = root.appending(path: "a.mkv")
            let second = root.appending(path: "b.mkv")
            let pending = PendingDeletion(store: try makeStore(), delay: .seconds(60))

            await pending.schedule([first], message: "")
            await pending.commit()
            await pending.schedule([second], message: "")

            #expect(!exists(first))
            #expect(exists(second))
            #expect(pending.batch?.items == [second])
            // 上一批删完后仍隐藏，直到下次提交，等片库重新加载掉它。
            #expect(pending.hidden == [first, second])
        }
    }

    @Test func playingVideoIsNotDeleted() async throws {
        try await withFiles(["a.mkv"]) { root in
            let video = root.appending(path: "a.mkv")
            let pending = PendingDeletion(store: try makeStore(), delay: .seconds(60))

            await pending.schedule([video], message: "")
            pending.playing = video
            await pending.commit()

            #expect(exists(video))
            #expect(pending.errorMessage != nil)
            #expect(pending.hidden.isEmpty)
        }
    }

    @Test func commitWithoutPendingReleasesEarlierRows() async throws {
        try await withFiles(["a.mkv"]) { root in
            let video = root.appending(path: "a.mkv")
            let pending = PendingDeletion(store: try makeStore(), delay: .seconds(60))

            await pending.schedule([video], message: "")
            await pending.commit()
            #expect(pending.hidden == [video])
            // 同名文件重新导入前会先提交，不能继续被隐藏。
            await pending.commit()
            #expect(pending.hidden.isEmpty)
        }
    }
}
