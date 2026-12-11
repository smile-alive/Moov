import Foundation

/// 设置页「字幕样式」一行的摘要，例如「中 · 描边」。
enum SubtitleStyleSummary {
    enum Size: Equatable {
        case small, medium, large

        /// 滑块步长 0.1，默认 1.0 视为「中」。
        init(fontScale: Double) {
            self = fontScale < 0.95 ? .small : fontScale > 1.05 ? .large : .medium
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
