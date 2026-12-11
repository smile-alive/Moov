import Foundation

/// HUD 和进度条的文本和符号选择，与 view 分开以便测试。
enum HUDFormat {
    /// 进度条的读屏值，如 "12 minutes, 34 seconds of 1 hour, 23 minutes"；时长未知时只读当前位置。
    /// 屏幕上的 `m:ss` 读出来是一串数字和斜杠，听不出哪个是位置、哪个是总长。
    static func spokenPosition(current: Double, duration: Double, locale: Locale = .current) -> String {
        let position = spokenDuration(current, locale: locale)
        guard duration > 0 else { return position }
        return String(localized: "\(position) of \(spokenDuration(duration, locale: locale))", in: locale)
    }

    private static func spokenDuration(_ seconds: Double, locale: Locale) -> String {
        let whole = seconds.isFinite ? max(Int(seconds.rounded(.down)), 0) : 0
        return Duration.seconds(whole).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .wide).locale(locale))
    }

    /// 前进为 "+20 s"，后退为 "−20 s"（U+2212）。
    static func skipText(_ direction: PlayerModel.SkipDirection, totalSeconds: Int, locale: Locale = .current) -> String
    {
        (direction == .backward ? TimeFormat.minus : "+") + String(localized: "\(totalSeconds) s", in: locale)
    }

    /// "+7:18 · 2:46:12 total"；时长未知时省略 total 部分。
    static func seekDetail(delta: Double, duration: Double, locale: Locale = .current) -> String {
        let offset = TimeFormat.signedOffset(delta)
        return duration > 0 ? String(localized: "\(offset) · \(TimeFormat.clock(duration)) total", in: locale) : offset
    }

    /// 自由缩放倍数，相对 fit 后的画面，如 "1.8×"。
    static func zoomScale(_ scale: CGFloat, locale: Locale = .current) -> String {
        Double(scale).formatted(.number.precision(.fractionLength(1)).locale(locale)) + "×"
    }

    /// 缩放浮层和播报的文字：fit、fill 用本地化的名称，自由缩放用倍数。
    static func zoomLabel(_ mode: PlayerModel.PictureMode, scale: CGFloat, locale: Locale = .current) -> String {
        switch mode {
        case .fit: String(localized: "Fit", in: locale)
        case .fill: String(localized: "Fill", in: locale)
        case .custom: zoomScale(scale, locale: locale)
        }
    }

    static func volumeSymbol(_ level: Double) -> String {
        level <= 0 ? "speaker.slash.fill" : "speaker.wave.3.fill"
    }

    static func percent(_ level: Double) -> Int {
        Int((min(max(level, 0), 1) * 100).rounded())
    }
}
