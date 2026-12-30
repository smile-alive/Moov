import Foundation

nonisolated enum TimeFormat {
    static let minus = "\u{2212}"

    static func clock(_ seconds: Double) -> String {
        let whole = seconds.isFinite ? max(Int(seconds.rounded(.down)), 0) : 0
        let pattern: Duration.TimeFormatStyle.Pattern = whole >= 3600 ? .hourMinuteSecond : .minuteSecond
        return Duration.seconds(whole).formatted(.time(pattern: pattern).locale(Locale(identifier: "en_US_POSIX")))
    }

    static func remaining(current: Double, duration: Double) -> String {
        minus + clock(max(duration - current, 0))
    }

    /// 不足一秒的负偏移也显示为正零。
    static func signedOffset(_ seconds: Double) -> String {
        let magnitude = seconds.isFinite ? abs(seconds) : 0
        return (seconds < 0 && magnitude >= 1 ? minus : "+") + clock(magnitude)
    }
}
