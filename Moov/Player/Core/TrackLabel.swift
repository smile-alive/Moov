import Foundation

/// 音轨和字幕轨的说明文字，播放页面板和片库的片源信息共用。
enum TrackLabel {
    /// 语言代码的本地化名称；没有语言或是 "und" 时为 nil。
    static func languageName(_ language: String?, locale: Locale = .current) -> String? {
        guard let language, !language.isEmpty, language.lowercased() != "und" else { return nil }
        return locale.localizedString(forIdentifier: language) ?? language.uppercased()
    }

    /// 字幕轨的说明，如 "内嵌 · 英语 · SRT"。
    static func subtitleDetail(isExternal: Bool, language: String?, codec: String, locale: Locale = .current) -> String
    {
        let source = isExternal ? String(localized: "External", in: locale) : String(localized: "Embedded", in: locale)
        return [source, languageName(language, locale: locale), SubtitleCodec.label(codec)].compactMap { $0 }.joined(
            separator: " · ")
    }
}
