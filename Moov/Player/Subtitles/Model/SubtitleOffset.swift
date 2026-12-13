import Foundation

/// 正数表示字幕延后。
enum SubtitleOffset {
    static let limit = 30.0
    private static let stepsPerSecond = 10.0
    static let step = 1 / stepsPerSecond

    static func clamped(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        // 按步长取整，避免反复加 0.1 累积浮点误差。
        return min(max((value * stepsPerSecond).rounded() / stepsPerSecond, -limit), limit)
    }

    static func isActive(start: Double, end: Double, sourceTime: Double, offset: Double) -> Bool {
        let t = sourceTime - offset
        return start <= t && t < end
    }
}
