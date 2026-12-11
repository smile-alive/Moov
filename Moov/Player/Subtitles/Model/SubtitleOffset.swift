import Foundation

/// 用户设置的字幕时间偏移，正数表示字幕延后，步长 0.1 s，范围 ±30 s。
enum SubtitleOffset {
    static let limit = 30.0
    /// 每秒的步数；按「乘再除」取整，0.3 这类值才能精确落在 0.3 上。
    private static let stepsPerSecond = 10.0
    static let step = 1 / stepsPerSecond

    static func clamped(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        // 四舍五入到步长，避免反复加 0.1 累积浮点误差。
        return min(max((value * stepsPerSecond).rounded() / stepsPerSecond, -limit), limit)
    }

    /// 字幕显示条件为 `start <= sourceTime - offset < end`。
    static func isActive(start: Double, end: Double, sourceTime: Double, offset: Double) -> Bool {
        let t = sourceTime - offset
        return start <= t && t < end
    }
}
