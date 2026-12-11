import Foundation

/// 设置页可选的首选语言，使用 ISO 639-1 代码，和 `SubtitleMatcher.language(forTag:)` 产出的代码一致。
/// 引擎按语言匹配并忽略地区和文字变体，例如 `zh` 能匹配 `zh-Hans`、`chi` 以及 `chs` 转出的 `zh-Hans`。
enum LanguageOption {
    static let codes = ["zh", "en", "ja", "ko", "fr", "de", "es", "ru"]

    /// 空字符串表示不指定语言，即音轨里的「原声」，存储时对应空数组。
    static let unspecified = ""

    static func name(for code: String, locale: Locale = .current) -> String {
        locale.localizedString(forLanguageCode: code)?.localizedCapitalized ?? code
    }

    /// 设置项存成数组供引擎按顺序匹配，页面只编辑第一项。
    static func selection(from stored: [String]) -> String {
        stored.first ?? unspecified
    }

    static func stored(from selection: String) -> [String] {
        selection.isEmpty ? [] : [selection]
    }
}
