import AetherEngine
import CoreGraphics
import Observation
import os

@Observable @MainActor final class ScrubPreviewLoader {
    /// 拖动预览卡片里帧的显示尺寸，取帧宽度按它的 3 倍（@3x 屏）。
    static let previewSize = CGSize(width: 160, height: 90)

    private(set) var image: CGImage?

    var isAvailable: Bool { engine.supportsCacheBackedStills }

    @ObservationIgnored private let engine: AetherEngine
    @ObservationIgnored private var queue = ScrubPreviewQueue()
    // 由 `end()` 递增，之后才返回的解码结果不能影响下一次 scrub。
    @ObservationIgnored private var scrub = 0
    // engine 的 isCancelled 闭包不在宿主 task 上运行，所以不能用 Task.isCancelled。
    @ObservationIgnored private var cancelled = OSAllocatedUnfairLock(initialState: false)

    init(engine: AetherEngine) {
        self.engine = engine
    }

    func request(at seconds: Double) {
        guard engine.supportsCacheBackedStills, let first = queue.request(seconds) else { return }
        let flag = cancelled
        let scrub = scrub
        Task { [engine] in
            var target: Double? = first
            while let seconds = target {
                let generation = engine.scrubPreviewSourceGeneration
                let frame = await engine.scrubPreviewFrame(
                    atSeconds: seconds, refined: false, maxWidth: Int(Self.previewSize.width) * 3,
                    isCancelled: { flag.withLock { $0 } })
                guard scrub == self.scrub else { return }
                if generation == engine.scrubPreviewSourceGeneration { image = frame?.image }
                target = queue.finished()
            }
        }
    }

    /// scrub 结束时丢弃进行中的任务、当前帧和 engine 的解码器（4K 解码器占用 100 MB 以上）。
    func end() {
        cancelled.withLock { $0 = true }
        cancelled = OSAllocatedUnfairLock(initialState: false)
        scrub += 1
        queue = ScrubPreviewQueue()
        image = nil
        Task { [engine] in await engine.releaseScrubPreviewDecoders() }
    }
}
