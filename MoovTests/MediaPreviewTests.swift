import Foundation
import Testing

@testable import Moov

struct MediaPreviewTests {
    // MARK: 缓存 key

    @Test func cacheKeyIsStableAndChangesWithTheFile() {
        let date = Date(timeIntervalSince1970: 1_700_000_000.5)
        let key = MediaCache.key(relativePath: "Films/Movie.mkv", size: 100, modified: date)

        #expect(key == MediaCache.key(relativePath: "Films/Movie.mkv", size: 100, modified: date))
        #expect(key.count == 64)
        #expect(key.allSatisfy { $0.isHexDigit })
        #expect(key != MediaCache.key(relativePath: "Films/Movie.mkv", size: 101, modified: date))
        #expect(key != MediaCache.key(relativePath: "Films/Movie.mkv", size: 100, modified: date.addingTimeInterval(1)))
        #expect(key != MediaCache.key(relativePath: "Movie.mkv", size: 100, modified: date))
    }

    @Test func cacheRoundTripsInfoAndRemembersMissingThumbnails() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "MediaCacheTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let info = MediaInfo(duration: 9832, containerFormat: "matroska,webm", width: 3840, height: 2160, isHDR: true)

        #expect(MediaCache.read("missing", in: directory) == nil)
        MediaCache.write(info, jpeg: nil, key: "failed", in: directory)
        let cached = try #require(MediaCache.read("failed", in: directory))
        #expect(cached.info == info)
        #expect(cached.thumbnail == nil)
    }

    // MARK: 生成

    /// 临时目录里内容不是任何容器的「视频」，probe 一定失败。属性按这个目录读，key 和磁盘上的文件一致。
    private func brokenVideo(in directory: URL) throws -> LibraryVideo {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "broken.mkv")
        try Data(repeating: 0x2A, count: 4096).write(to: url)
        return try LibraryVideo(file: VideoFile(url: url), documents: directory)
    }

    @Test func probeFailureIsCachedAsUnknown() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "MediaPreviewGenerate-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let video = try brokenVideo(in: directory)
        let cache = directory.appending(path: "Cache")

        let (preview, fileChanged) = await MediaPreviewLoader.generate(video, cacheDirectory: cache)

        #expect(!fileChanged)
        #expect(preview?.info == .unknown)
        #expect(preview?.thumbnail == nil)
        #expect(MediaCache.read(video.cacheKey, in: cache)?.info == .unknown)
    }

    /// 读完属性后文件又被写入（拷贝进行中）：不把写到一半的文件记成失败。
    @Test func fileChangedDuringGenerationIsNotCached() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: "MediaPreviewGenerate-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let video = try brokenVideo(in: directory)
        let cache = directory.appending(path: "Cache")
        let handle = try FileHandle(forWritingTo: video.file.url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(repeating: 0x2A, count: 4096))
        try handle.close()

        let (preview, fileChanged) = await MediaPreviewLoader.generate(video, cacheDirectory: cache)

        #expect(fileChanged)
        #expect(preview == nil)
        #expect(MediaCache.read(video.cacheKey, in: cache) == nil)
    }

    // MARK: 副标题

    @Test func summarizesFullInfo() {
        let info = MediaInfo(duration: 9832, containerFormat: "matroska,webm", width: 3840, height: 2160, isHDR: true)
        #expect(MediaInfo.summary(info, fileExtension: "mkv") == "2:43:52 · MKV · 4K HDR")
        let sdr = MediaInfo(
            duration: 95, containerFormat: "mov,mp4,m4a,3gp,3g2,mj2", width: 1920, height: 1080, isHDR: false)
        #expect(MediaInfo.summary(sdr, fileExtension: "mp4") == "1:35 · MP4 · 1080p")
    }

    @Test func summarizesOnlyWhatIsKnown() {
        #expect(MediaInfo.summary(nil, fileExtension: "mkv") == "MKV")
        #expect(MediaInfo.summary(.unknown, fileExtension: "avi") == "AVI")
        #expect(MediaInfo.summary(nil, fileExtension: "") == "")
    }

    // MARK: 排队

    /// `file` 默认按 key 取名；同一个文件换了 key（还在拷贝）时传同一个 `file`。
    private func video(_ key: String, file: String? = nil) -> LibraryVideo {
        let name = file ?? key
        return LibraryVideo(
            file: VideoFile(url: URL(filePath: "/\(name).mkv")), relativePath: name, added: .distantPast, cacheKey: key)
    }

    /// 文件还在拷贝时同一行换了 key：旧 key 排着的请求作废，正在生成的跑完后不放回队列。
    @Test func newKeyForTheSameFileDropsTheStaleRequest() {
        var queue = MediaPreviewQueue()
        queue.request(video("a1", file: "a"))
        queue.request(video("b"))
        queue.request(video("a2", file: "a"))
        #expect(queue.pending.map(\.cacheKey) == ["b", "a2"])
        // 旧 key 的请求方已经清掉，最后一次撤销新 key 就移出队列。
        queue.cancel(video("a2", file: "a"))
        #expect(queue.pending.map(\.cacheKey) == ["b"])

        #expect(queue.next()?.cacheKey == "b")
        queue.request(video("b2", file: "b"))
        queue.finished(requeue: true)
        #expect(queue.pending.map(\.cacheKey) == ["b2"])
    }

    @Test func queueRunsOneAtATimeInRequestOrder() {
        var queue = MediaPreviewQueue()
        queue.request(video("a"))
        queue.request(video("b"))
        queue.request(video("a"))

        #expect(queue.next()?.cacheKey == "a")
        #expect(queue.next() == nil)
        queue.request(video("a"))
        #expect(queue.pending.map(\.cacheKey) == ["b"])
        queue.finished(requeue: false)
        #expect(queue.next()?.cacheKey == "b")
        queue.finished(requeue: false)
        #expect(queue.next() == nil)
    }

    @Test func queueDropsCancelledRequestsThatHaveNotStarted() {
        var queue = MediaPreviewQueue()
        queue.request(video("a"))
        queue.request(video("b"))
        _ = queue.next()

        queue.cancel(video("a"))
        queue.cancel(video("b"))
        #expect(queue.running?.cacheKey == "a")
        #expect(queue.pending.isEmpty)
    }

    /// 同一视频在「继续观看」和列表里各请求一次：一行滚出屏幕不撤掉另一行的请求。
    @Test func cancelOnlyDropsTheRequestWhenEveryRequesterLeft() {
        var queue = MediaPreviewQueue()
        queue.request(video("a"))
        queue.request(video("a"))

        queue.cancel(video("a"))
        #expect(queue.pending.map(\.cacheKey) == ["a"])
        queue.cancel(video("a"))
        #expect(queue.pending.isEmpty)
        // 没有对应请求的撤销不影响计数。
        queue.cancel(video("a"))
        queue.request(video("a"))
        #expect(queue.pending.map(\.cacheKey) == ["a"])
    }

    @Test func interruptedTaskIsRequeuedOnlyWhileSomeoneStillWantsIt() {
        var queue = MediaPreviewQueue()
        queue.request(video("a"))
        queue.request(video("a"))
        _ = queue.next()

        queue.finished(requeue: true)
        queue.cancel(video("a"))
        #expect(queue.pending.map(\.cacheKey) == ["a"])

        _ = queue.next()
        queue.cancel(video("a"))
        queue.finished(requeue: true)
        #expect(queue.pending.isEmpty)
        #expect(queue.next() == nil)
    }

    @Test func pausedQueueHoldsWorkAndRetriesTheInterruptedOneFirst() {
        var queue = MediaPreviewQueue()
        queue.request(video("a"))
        queue.request(video("b"))
        _ = queue.next()

        queue.isPaused = true
        queue.finished(requeue: true)
        #expect(queue.next() == nil)
        queue.isPaused = false
        #expect(queue.next()?.cacheKey == "a")
    }

    @Test func thermalThrottlingHoldsWorkIndependentlyOfPlayback() {
        var queue = MediaPreviewQueue()
        queue.request(video("a"))

        queue.isThermallyThrottled = true
        queue.isPaused = true
        queue.isPaused = false
        #expect(queue.next() == nil)
        queue.isThermallyThrottled = false
        #expect(queue.next()?.cacheKey == "a")
    }

    // MARK: 搜索结果所在文件夹

    @Test func namesTheSubfolderOfSearchResults() {
        let root = URL(filePath: "/app/Documents", directoryHint: .isDirectory)
        #expect(LibraryVideo.subfolderPath(of: root.appending(path: "Movie.mkv"), in: root) == nil)
        #expect(LibraryVideo.subfolderPath(of: root.appending(path: "Films/2024/Movie.mkv"), in: root) == "Films/2024")
        #expect(
            LibraryVideo.subfolderPath(
                of: root.appending(path: "Films/2024/Movie.mkv"), in: root.appending(path: "Films")) == "2024")
        #expect(LibraryVideo.subfolderPath(of: URL(filePath: "/elsewhere/Movie.mkv"), in: root) == nil)
    }
}
