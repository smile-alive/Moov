import AetherEngine
import CoreGraphics
import Foundation
import Observation

/// engine 的 `scrubPreviewFrame` 只解码播放位置附近已缓存的片段，原生路线下拖远了就返回 nil；
/// Moov 只播本地文件，所以直接用 `FrameExtractor` 从文件取关键帧，哪里都能取到，也不碰播放管线。
@Observable @MainActor final class ScrubPreviewLoader {
    /// 拖动预览里帧的显示尺寸，取帧宽度按它的 3 倍（@3x 屏）。
    static let previewSize = CGSize(width: 192, height: 108)

    private(set) var image: CGImage?

    var isAvailable: Bool { engine.supportsCacheBackedStills }

    @ObservationIgnored private let engine: AetherEngine
    // 整个播放页共用一个：按秒缓存最近 24 帧，来回拖到同一处直接命中；闲置 10 秒后自己关掉解码器、清缓存，下次再开。
    @ObservationIgnored private let extractor: FrameExtractor
    @ObservationIgnored private var queue = ScrubPreviewQueue()
    // 由 `end()` 递增，之后才返回的解码结果不能影响下一次 scrub。
    @ObservationIgnored private var scrub = 0

    init(engine: AetherEngine, url: URL) {
        self.engine = engine
        extractor = FrameExtractor(url: url)
    }

    func request(at seconds: Double) {
        guard isAvailable, let first = queue.request(seconds) else { return }
        let scrub = scrub
        Task { [extractor] in
            var target: Double? = first
            while let seconds = target {
                let frame = await extractor.thumbnail(at: seconds, maxWidth: Int(Self.previewSize.width) * 3)
                guard scrub == self.scrub else { return }
                // 取不到时留着上一帧，不闪成空框。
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
