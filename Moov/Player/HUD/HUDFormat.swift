import Foundation

enum HUDFormat {
    /// VoiceOver 会逐字朗读时间分隔符，改用带单位的时长。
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

    static func skipText(_ direction: PlayerModel.SkipDirection, totalSeconds: Int, locale: Locale = .current) -> String
    {
        (direction == .backward ? TimeFormat.minus : "+") + String(localized: "\(totalSeconds) s", in: locale)
    }

    static func seekDetail(delta: Double, duration: Double, locale: Locale = .current) -> String {
        let offset = TimeFormat.signedOffset(delta)
        return duration > 0 ? String(localized: "\(offset) · \(TimeFormat.clock(duration)) total", in: locale) : offset
    }

    static func zoomScale(_ scale: CGFloat, locale: Locale = .current) -> String {
        Double(scale).formatted(.number.precision(.fractionLength(1)).locale(locale)) + "×"
    }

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
