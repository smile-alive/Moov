import Foundation

/// 引擎按语言匹配，`zh` 也能匹配 `zh-Hans` 和 `chi`。
enum LanguageOption {
    static let codes = ["zh", "en", "ja", "ko", "fr", "de", "es", "ru"]

    static let unspecified = ""

    static func name(for code: String, locale: Locale = .current) -> String {
        locale.localizedString(forLanguageCode: code)?.localizedCapitalized ?? code
    }

    /// 引擎接受语言列表，设置页只编辑首选项。
    static func selection(from stored: [String]) -> String {
        stored.first ?? unspecified
    }

    static func stored(from selection: String) -> [String] {
        selection.isEmpty ? [] : [selection]
    }
}
