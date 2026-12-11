import Foundation

/// 视频再次打开时从哪里开始播放（PRD 5.4）。
enum ResumePolicy {
    /// 已保存的位置低于这个值（秒），视为「没怎么看」。
    static let minimumPosition: Double = 5
    /// 剩余时间少于这个值（秒），视为已看完，下次从头播放。
    static let finishedRemaining: Double = 30

    /// 返回给 `load` 的起始位置，0 表示从头开始。
    /// `duration` 是与位置一起保存的时长，0 表示从未得到过。
    static func startPosition(saved: Double, duration: Double) -> Double {
        guard saved.isFinite, duration.isFinite,
            saved >= minimumPosition,
            duration - saved >= finishedRemaining
        else { return 0 }
        return saved
    }
}
