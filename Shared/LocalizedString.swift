import Foundation

nonisolated extension String {
    /// `String(localized:locale:)` 的 locale 只影响参数格式。测试用 `LocalizedStringResource` 指定译文语言。
    init(localized key: String.LocalizationValue, in locale: Locale) {
        self.init(localized: LocalizedStringResource(key, locale: locale))
    }
}
