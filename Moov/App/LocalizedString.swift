import Foundation

extension String {
    /// 让测试可以固定语言。`String(localized:locale:)` 的 `locale` 只用于格式化参数，
    /// 文案仍按 App 的语言查找。
    init(localized key: String.LocalizationValue, in locale: Locale) {
        self.init(localized: LocalizedStringResource(key, locale: locale))
    }
}
