import Foundation

/// 设置页可选的首选语言。代码用 ISO 639-1：引擎按语言匹配，忽略地区和文字变体（`zh` 能匹配 `zh-Hans`、`chi`、`chs` 转出的 `zh-Hans`），
/// 和 `SubtitleMatcher.language(forTag:)` 产出的代码一致。
enum LanguageOption {
    static let codes = ["zh", "en", "ja", "ko", "fr", "de", "es", "ru"]

    /// 空字符串表示不指定语言（音轨的「原声」），存储时对应空数组。
    static let unspecified = ""

    static func name(for code: String, locale: Locale = .current) -> String {
        locale.localizedString(forLanguageCode: code)?.localizedCapitalized ?? code
    }

    /// 设置项存成数组（引擎按顺序匹配），页面只编辑第一项。
    static func selection(from stored: [String]) -> String {
        stored.first ?? unspecified
    }

    static func stored(from selection: String) -> [String] {
        selection.isEmpty ? [] : [selection]
    }
}
