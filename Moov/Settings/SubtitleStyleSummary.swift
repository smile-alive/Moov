import Foundation

/// 设置页「字幕样式」一行的摘要，例如「中 · 描边」。
enum SubtitleStyleSummary {
    enum Size: Equatable {
        case small, medium, large

        /// 和默认字号相差不到半个滑块步长的视为「中」，滑块存下的浮点误差不会被归错档。
        init(fontScale: Double) {
            let center = PlayerSettings.Default.subtitleFontScale
            let tolerance = PlayerSettings.subtitleFontScaleStep / 2
            self = fontScale < center - tolerance ? .small : fontScale > center + tolerance ? .large : .medium
        }

        var title: LocalizedStringResource {
            switch self {
            case .small: "Small"
            case .medium: "Medium"
            case .large: "Large"
            }
        }
    }

    static func text(fontScale: Double, outline: Bool, usesSystemStyle: Bool, locale: Locale = .current) -> String {
        if usesSystemStyle { return String(localized: "System", in: locale) }
        var title = Size(fontScale: fontScale).title
        title.locale = locale
        let size = String(localized: title)
        let edge = outline ? String(localized: "Outline", in: locale) : String(localized: "No Outline", in: locale)
        return String(localized: "\(size) · \(edge)", in: locale)
    }
}
