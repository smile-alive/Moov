import AetherEngine
import Foundation

/// `PlayerModel` 里不碰引擎的播放规则，抽出来单测。
enum PlaybackPolicy {
    /// 一次跳转提交后要做的事。
    enum SeekAction: Equatable {
        /// 正常播放中，直接精确 seek。
        case seek
        /// 播放已结束，引擎不接受 seek，从落点重新加载。
        case reload
        /// 结束后的重新加载还没完成，只记下落点，加载完成后补一次 seek。
        case deferUntilLoaded
        case ignore
    }

    /// 引擎把结尾前 0.5 秒（`endOfMediaEpsilonSeconds`）内都当作片尾，从那里加载后 `play()` 会先跳回 0。
    /// 留出比它大的余量，结束后贴着结尾的落点按「停在结尾」处理。
    static let endTolerance: Double = 1

    /// 写进播放记录的位置；nil 表示这时的读数不可信，不保存。
    /// 加载中和失败的会话读数为 0；引擎自己重载期间 phase 仍是 `.ready`，位置保持最后一个真实值。
    static func savedPosition(phase: PlayerModel.Phase, position: Double, duration: Double) -> Double? {
        guard duration > 0, position.isFinite else { return nil }
        switch phase {
        // 结束后引擎时钟可能停在 duration 之前；记成结尾，ResumePolicy 才会从头开始。
        case .ended: return duration
        case .ready: return min(max(position, 0), duration)
        case .idle, .loading, .failed: return nil
        }
    }

    /// 双击、按钮或 VoiceOver 调节的跳转落点，不超出片头片尾。
    static func skipTarget(from current: Double, by delta: Double, duration: Double) -> Double {
        min(max(current + delta, 0), duration)
    }

    /// 播放结束后把进度移到 `target`，早于结尾就从那里重新加载接着播，到了结尾就停着不动。
    /// 引擎把结束当成终态，结束后的 seek 一律忽略，所以只能重新加载。
    static func reloadsAfterEnd(target: Double, duration: Double) -> Bool {
        target < duration - endTolerance
    }

    /// `reloadingAfterEnd` 表示结束后从某处重新加载、还没完成。
    static func seekAction(
        phase: PlayerModel.Phase, reloadingAfterEnd: Bool, target: Double, duration: Double
    ) -> SeekAction {
        switch phase {
        case .ready: .seek
        case .ended: reloadsAfterEnd(target: target, duration: duration) ? .reload : .ignore
        case .loading: reloadingAfterEnd ? .deferUntilLoaded : .ignore
        case .idle, .failed: .ignore
        }
    }

    /// 这个方向的 skip 会真正跳转（不含锁定判断）。结束后往后跳没有去处；
    /// 结束后的重新加载期间照样接受，连续双击才能接着累加。
    static func acceptsSkip(
        _ direction: PlayerModel.SkipDirection, phase: PlayerModel.Phase, canSeek: Bool, reloadingAfterEnd: Bool
    ) -> Bool {
        switch phase {
        case .ready: canSeek
        case .ended: canSeek && direction == .backward
        case .loading: reloadingAfterEnd
        case .idle, .failed: false
        }
    }

    /// 拖动没有移动过进度（手指按下就松开，或拖回原处且没 seek 过）时不算一次跳转。
    static func scrubCommits(origin: Double, target: Double, didSeek: Bool) -> Bool {
        didSeek || target != origin
    }

    /// 取消拖动时要 seek 回去的位置；拖动中没真正 seek 过（节流没放行，或结束态只改了显示）时不用 seek。
    static func scrubCancelSeek(origin: Double, didSeek: Bool) -> Double? {
        didSeek ? origin : nil
    }

    /// 时钟 tick 能否写进进度。拖动中、引擎重建中、结束后重新加载中都会读到旧值或 0，
    /// 精确 seek 落点前的 tick 带的也是旧位置。
    static func acceptsClockTick(
        isScrubbing: Bool, engineReloading: Bool, holdsTimeline: Bool, awaitingLanding: Bool
    ) -> Bool {
        !isScrubbing && !engineReloading && !holdsTimeline && !awaitingLanding
    }

    /// 引擎发布的 duration 能否显示。结束后重新加载期间 `stop()` 发布的 0 不收，
    /// 引擎自己重建会话时发布的 0 也不收。
    static func acceptsDuration(_ duration: Double, holdsTimeline: Bool, engineReloading: Bool) -> Bool {
        !holdsTimeline && !(engineReloading && duration == 0)
    }

    /// 这个 seek 事件是否结束了等待中的精确 seek。按目标位置匹配，因为引擎要等 seek 开始后才分配 id。
    /// `.superseded` 只说明有更新的 seek 接手，常常就是这次精确 seek 顶掉的节流 seek，落点还没到。
    static func endsLanding(_ event: SeekEvent, target: Double) -> Bool {
        event.isTerminal && event.outcome != .superseded && abs(event.target - target) < 0.5
    }

    /// 失败页的分类。文件在后台被删掉或移走时，重建同样会失败；这时提示文件不在了，不让用户怀疑文件损坏。
    static func failure(forFileAt url: URL) -> PlayerModel.Failure {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) ? .unplayable : .fileMissing
    }

    /// 控件 3 秒后自动隐藏的条件（PRD 5.1）。暂停、拖动、打开面板时不隐藏。
    /// VoiceOver 开着时一直显示，因为隐藏的控件不在无障碍树里，用户找不到。
    static func autoHides(
        controlsVisible: Bool, isPlaying: Bool, isScrubbing: Bool, panelOpen: Bool,
        phase: PlayerModel.Phase, voiceOverRunning: Bool
    ) -> Bool {
        controlsVisible && isPlaying && !isScrubbing && !panelOpen && phase == .ready && !voiceOverRunning
    }
}
