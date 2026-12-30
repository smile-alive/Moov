import Foundation

nonisolated enum TrackLabel {
    static func languageName(_ language: String?, locale: Locale = .current) -> String? {
        guard let language, !language.isEmpty, language.lowercased() != "und" else { return nil }
        return locale.localizedString(forIdentifier: language) ?? language.uppercased()
    }

    static func subtitleDetail(isExternal: Bool, language: String?, codec: String, locale: Locale = .current) -> String
    {
        let source = isExternal ? String(localized: "External", in: locale) : String(localized: "Embedded", in: locale)
        return [source, languageName(language, locale: locale), SubtitleCodec.label(codec)].compactMap { $0 }.joined(
            separator: " · ")
    }
}
