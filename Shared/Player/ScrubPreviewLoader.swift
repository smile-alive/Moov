import AetherEngine
import CoreGraphics
import Foundation
import Observation

/// 原生播放时 `scrubPreviewFrame` 只能读取附近的缓存。远距离跳转用 `FrameExtractor` 直接从本地文件取帧。
@Observable @MainActor final class ScrubPreviewLoader {
    static let previewSize = CGSize(width: 192, height: 108)

    private(set) var image: CGImage?

    var isAvailable: Bool { engine.supportsCacheBackedStills }

    @ObservationIgnored private let engine: AetherEngine
    @ObservationIgnored private let extractor: FrameExtractor
    @ObservationIgnored private var queue = ScrubPreviewQueue()
    // 丢弃上一次拖动结束后才解码完成的帧。
    @ObservationIgnored private var scrub = 0

    init(engine: AetherEngine, url: URL) {
        self.engine = engine
        extractor = FrameExtractor(url: url)
    }

    func request(at seconds: Double, rotation: Int) {
        guard isAvailable, let first = queue.request(seconds) else { return }
        let scrub = scrub
        Task { [extractor, engine] in
            var target: Double? = first
            while let seconds = target {
                // 进度从 0 起算，取帧要用文件自带的时间戳。TS 的时间戳通常不从 0 开始。
                let start = engine.sourceTime - engine.currentTime
                let width = VideoRotation.decodeWidth(
                    upright: Int(Self.previewSize.width) * 3, width: Int(engine.sourceVideoWidth),
                    height: Int(engine.sourceVideoHeight), degrees: rotation)
                var frame = await extractor.thumbnail(at: seconds + start, maxWidth: width)
                if let decoded = frame, rotation != 0 {
                    frame = try? await OffMain.run { VideoRotation.upright(decoded, degrees: rotation) }
                }
                guard scrub == self.scrub else { return }
                if let frame { image = frame }
                target = queue.finished()
            }
        }
    }

    func end() {
        scrub += 1
        queue = ScrubPreviewQueue()
        image = nil
    }
}
