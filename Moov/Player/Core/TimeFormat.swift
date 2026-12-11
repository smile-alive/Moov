import Foundation

/// 进度条和 HUD 的时间标签：不满一小时用 `m:ss`，满一小时用 `h:mm:ss`。
enum TimeFormat {
    /// U+2212，设计稿里负时间用的排版减号。
    static let minus = "\u{2212}"

    /// 舍去小数，标签只在整秒变化。
    static func clock(_ seconds: Double) -> String {
        let whole = seconds.isFinite ? max(Int(seconds.rounded(.down)), 0) : 0
        let pattern: Duration.TimeFormatStyle.Pattern = whole >= 3600 ? .hourMinuteSecond : .minuteSecond
        return Duration.seconds(whole).formatted(.time(pattern: pattern).locale(Locale(identifier: "en_US_POSIX")))
    }

    /// 剩余时间，始终显示为负数："−1:23"。
    static func remaining(current: Double, duration: Double) -> String {
        minus + clock(max(duration - current, 0))
    }

    /// 带符号的偏移量，如 seek 的差值："+7:18"、"−0:05"。不足一秒一律显示 "+0:00"。
    static func signedOffset(_ seconds: Double) -> String {
        let magnitude = seconds.isFinite ? abs(seconds) : 0
        return (seconds < 0 && magnitude >= 1 ? minus : "+") + clock(magnitude)
    }
}
