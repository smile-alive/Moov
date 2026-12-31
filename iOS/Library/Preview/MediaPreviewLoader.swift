import AetherEngine
import OSLog
import Observation
import UIKit

@Observable @MainActor final class MediaPreviewLoader {
    /// 缩略图常驻内存，每张约 0.5 MB。片库达到上千个视频时改用 LRU 缓存。
    private(set) var previews: [String: MediaPreview] = [:]
    /// 目录通知不报告拷贝完成。文件仍在写入时，通知片库稍后重读。
    private(set) var changedFileCount = 0

    @ObservationIgnored private var queue = MediaPreviewQueue()
    @ObservationIgnored private var worker: Task<Void, Never>?

    private nonisolated static let log = Logger(subsystem: "app.moov.Moov", category: "MediaPreview")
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
            queue.finished(requeue: preview == nil && Task.isCancelled)
            worker = nil
            startNext()
        }
    }

    /// 文件仍在写入时不缓存探测结果，否则残缺文件的失败记录会阻止重试。
    @concurrent nonisolated static func generate(
        _ video: LibraryVideo, cacheDirectory: URL = MediaCache.directory
    ) async -> (preview: MediaPreview?, fileChanged: Bool) {
        if let cached = MediaCache.read(video.cacheKey, in: cacheDirectory) { return (cached, false) }
        let url = video.file.url

        let cancellation = ProbeCancellation()
        let probe: SourceProbe
        do {
            // 同步探测不会响应 Task 取消，必须通过 `ProbeCancellation` 中断。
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
        guard !Task.isCancelled else { return (nil, false) }
        let info = MediaInfo(
            probe: probe, startTime: startTime(of: url, container: probe.containerFormat),
            rotation: await VideoRotation.read(url))
        guard !Task.isCancelled else { return (nil, false) }

        let outcome = await poster(url, info: info, maxWidth: thumbnailWidth)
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

    /// `maxWidth` 是转正后的宽。
    @concurrent nonisolated static func poster(_ url: URL, info: MediaInfo, maxWidth: Int) async -> StillOutcome {
        let width = VideoRotation.decodeWidth(
            upright: maxWidth, width: info.width, height: info.height, degrees: info.rotation)
        // MKV 记的时长可能是结束时间，也可能是片长，引擎的探测不区分。按短的算，不会取到片尾之外。
        let isMatroska = info.containerFormat?.contains("matroska") == true
        let span = isMatroska && info.duration > info.startTime ? info.duration - info.startTime : info.duration
        let outcome = await still(url, at: info.startTime + span * 0.1, maxWidth: width)
        guard case .image(let image) = outcome else { return outcome }
        return .image(VideoRotation.upright(image, degrees: info.rotation))
    }

    /// 取帧要用文件自带的时间戳，`SourceProbe` 不给起始时间，只能试解几帧。
    /// MP4、MOV 一族要解码才知道且通常从 0 开始，不值得这个开销，按 0 算。
    private nonisolated static func startTime(of url: URL, container: String?) -> Double {
        if container?.contains("mov") == true { return 0 }
        // 包数包含音频包。解码线程和重排会先扣住一二十帧，音轨包很密时也解不出帧，解不出再放大重试。
        for maxPackets in [32, 128, 1000] {
            let times = (try? AetherEngine.swDecodeProbe(url: url, maxPackets: maxPackets))?.frameTimesSeconds
            if let first = times?.filter(\.isFinite).min() { return first }
        }
        return 0
    }

    @concurrent private nonisolated static func still(
        _ url: URL, at seconds: Double, maxWidth: Int
    ) async -> StillOutcome {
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
