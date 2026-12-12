import AetherEngine
import OSLog
import Observation
import UIKit

/// 片库缩略图和媒体信息的后台生成（PRD 4.3 末段）。行出现时排队，一次只生成一个，低优先级，
/// 结果落盘缓存。播放时暂停，并打断正在生成的那个，不和播放器抢解码器。
@Observable @MainActor final class MediaPreviewLoader {
    /// key 是 `LibraryVideo.cacheKey`。
    /// shortcut: 解码好的缩略图一直留在内存里（每张约 0.5 MB），片库到上千个视频时改成按可见行淘汰的 LRU。
    private(set) var previews: [String: MediaPreview] = [:]
    /// 生成期间发现文件还在变（拷贝进行中）时递增。目录监听看不到拷贝完成，页面据此过一会儿重新加载，用新的 key 再生成。
    private(set) var changedFileCount = 0

    @ObservationIgnored private var queue = MediaPreviewQueue()
    @ObservationIgnored private var worker: Task<Void, Never>?

    private nonisolated static let log = Logger(subsystem: "dev.moov.app", category: "MediaPreview")
    /// 像素宽度，够列表里最大的缩略图在 3x 屏上用。
    private nonisolated static let thumbnailWidth = 480

    func request(_ video: LibraryVideo) {
        guard previews[video.cacheKey] == nil else { return }
        queue.request(video)
        startNext()
    }

    func cancel(_ video: LibraryVideo) {
        queue.cancel(video)
    }

    func pause() {
        queue.isPaused = true
        worker?.cancel()
    }

    func resume() {
        queue.isPaused = false
        startNext()
    }

    /// 过热（`.serious`、`.critical`）时暂停并打断正在生成的那个，回落后继续（PRD 2.1）。
    func setThermalState(_ state: ProcessInfo.ThermalState) {
        let throttled = state == .serious || state == .critical
        guard throttled != queue.isThermallyThrottled else { return }
        queue.isThermallyThrottled = throttled
        if throttled { worker?.cancel() } else { startNext() }
    }

    private func startNext() {
        guard let video = queue.next() else { return }
        worker = Task(priority: .utility) {
            let (preview, fileChanged) = await Self.generate(video)
            if let preview { previews[video.cacheKey] = preview }
            if fileChanged { changedFileCount += 1 }
            // 只有被暂停打断的才放回队列；其他没结果的情况留到行下次出现时再排。
            queue.finished(requeue: preview == nil && Task.isCancelled)
            worker = nil
            startNext()
        }
    }

    /// 先查磁盘缓存，没有就探测并取 10% 位置的帧。被取消、或文件在生成期间变了（还在拷贝，`fileChanged`）时
    /// 不返回结果也不写缓存，免得把写到一半的文件记成失败。`cacheDirectory` 只有测试会换。
    @concurrent nonisolated static func generate(
        _ video: LibraryVideo, cacheDirectory: URL = MediaCache.directory
    ) async -> (preview: MediaPreview?, fileChanged: Bool) {
        if let cached = MediaCache.read(video.cacheKey, in: cacheDirectory) { return (cached, false) }
        let url = video.file.url

        let cancellation = ProbeCancellation()
        let probe: SourceProbe
        do {
            // probe 同步阻塞，取消只能通过它自己的 token 传进去。
            probe = try await withTaskCancellationHandler {
                try AetherEngine.probe(url: url, cancellation: cancellation)
            } onCancel: {
                cancellation.cancel()
            }
        } catch {
            if Task.isCancelled { return (nil, false) }
            if video.fileChanged() { return (nil, true) }
            log.error("probe failed for \(url.lastPathComponent, privacy: .public): \(error, privacy: .public)")
            MediaCache.write(.unknown, jpeg: nil, key: video.cacheKey, in: cacheDirectory)
            return (MediaPreview(info: .unknown, thumbnail: nil), false)
        }
        let info = MediaInfo(probe: probe)
        guard !Task.isCancelled else { return (nil, false) }

        let outcome = await still(url, at: info.duration * 0.1, maxWidth: thumbnailWidth)
        let image: UIImage?
        switch outcome {
        case .image(let cgImage): image = UIImage(cgImage: cgImage)
        case .yielded: return (nil, false)
        case .unavailable: image = nil
        }
        guard !Task.isCancelled else { return (nil, false) }
        if video.fileChanged() { return (nil, true) }
        if image == nil { log.error("no thumbnail for \(url.lastPathComponent, privacy: .public)") }
        MediaCache.write(info, jpeg: image?.jpegData(compressionQuality: 0.8), key: video.cacheKey, in: cacheDirectory)
        return (MediaPreview(info: info, thumbnail: image.map { $0.preparingForDisplay() ?? $0 }), false)
    }

    @concurrent nonisolated static func still(_ url: URL, at seconds: Double, maxWidth: Int) async -> StillOutcome {
        let extractor = FrameExtractor(url: url)
        let outcome = await withTaskCancellationHandler {
            await extractor.thumbnailOutcome(at: seconds, maxWidth: maxWidth)
        } onCancel: {
            Task { await extractor.shutdown() }
        }
        await extractor.shutdown()
        return outcome
    }
}
