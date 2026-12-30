import AetherEngine
import Foundation

enum PlaybackPolicy {
    enum SeekAction: Equatable {
        case seek
        /// 引擎在播放结束后忽略 seek，只能从目标位置重新加载。
        case reload
        case deferUntilLoaded
        case ignore
    }

    /// 引擎会把最后 0.5 秒视为片尾，从这段时间重载会跳回片头。
    static let endTolerance: Double = 1

    /// 播完后引擎可能自己重建会话并继续播放，要回到 `.ready`。
    static func phase(
        _ phase: PlayerPhase, after state: PlaybackState, failure: @autoclosure () -> PlayerPhase.Failure
    ) -> PlayerPhase {
        switch state {
        case .playing, .paused: phase == .ended ? .ready : phase
        case .ended: phase == .ready ? .ended : phase
        case .error: phase == .loading || phase == .ready ? .failed(failure()) : phase
        case .idle, .loading, .seeking: phase
        }
    }

    static func savedPosition(phase: PlayerPhase, position: Double, duration: Double) -> Double? {
        guard duration > 0, position.isFinite else { return nil }
        switch phase {
        // 最后一次时钟回调可能早于片尾，按总时长记录才算看完。
        case .ended: return duration
        case .ready: return min(max(position, 0), duration)
        case .idle, .loading, .failed: return nil
        }
    }

    static func skipTarget(from current: Double, by delta: Double, duration: Double) -> Double {
        min(max(current + delta, 0), duration)
    }

    /// 片头片尾剩余不足一步时，提示里只计实际跳过的秒数。
    static func skippedSeconds(from current: Double, by delta: Double, duration: Double) -> Int {
        Int(abs(skipTarget(from: current, by: delta, duration: duration) - current).rounded())
    }

    static func reloadsAfterEnd(target: Double, duration: Double) -> Bool {
        target < duration - endTolerance
    }

    static func seekAction(
        phase: PlayerPhase, reloadingAfterEnd: Bool, target: Double, duration: Double
    ) -> SeekAction {
        switch phase {
        case .ready: .seek
        case .ended: reloadsAfterEnd(target: target, duration: duration) ? .reload : .ignore
        case .loading: reloadingAfterEnd ? .deferUntilLoaded : .ignore
        case .idle, .failed: .ignore
        }
    }

    /// 片尾重载期间仍接受跳转，连续双击才能累加。
    static func acceptsSkip(
        _ direction: SkipDirection, phase: PlayerPhase, canSeek: Bool, reloadingAfterEnd: Bool
    ) -> Bool {
        switch phase {
        case .ready: canSeek
        case .ended: canSeek && direction == .backward
        case .loading: reloadingAfterEnd
        case .idle, .failed: false
        }
    }

    static func scrubCommits(origin: Double, target: Double, didSeek: Bool) -> Bool {
        didSeek || target != origin
    }

    static func scrubCancelSeek(origin: Double, didSeek: Bool) -> Double? {
        didSeek ? origin : nil
    }

    static func acceptsClockTick(
        isScrubbing: Bool, engineReloading: Bool, holdsTimeline: Bool, awaitingLanding: Bool
    ) -> Bool {
        !isScrubbing && !engineReloading && !holdsTimeline && !awaitingLanding
    }

    static func acceptsDuration(_ duration: Double, holdsTimeline: Bool, engineReloading: Bool) -> Bool {
        !holdsTimeline && !(engineReloading && duration == 0)
    }

    /// 引擎开始 seek 后才分配 ID，只能按目标位置匹配。被取代的请求也可能有相同目标。
    static func endsLanding(_ event: SeekEvent, target: Double) -> Bool {
        event.isTerminal && event.outcome != .superseded && abs(event.target - target) < 0.5
    }

    static func failure(forFileAt url: URL) -> PlayerPhase.Failure {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) ? .unplayable : .fileMissing
    }

    static func autoHides(
        controlsVisible: Bool, isPlaying: Bool, isScrubbing: Bool, panelOpen: Bool,
        phase: PlayerPhase, voiceOverRunning: Bool
    ) -> Bool {
        controlsVisible && isPlaying && !isScrubbing && !panelOpen && phase == .ready && !voiceOverRunning
    }
}
