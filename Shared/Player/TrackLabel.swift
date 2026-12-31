import AetherEngine
import Foundation

nonisolated enum TrackLabel {
    static func audioTitle(_ track: TrackInfo, in tracks: [TrackInfo], locale: Locale = .current) -> String {
        title(track, in: tracks, locale: locale) { String(localized: "Audio Track \($0)", in: locale) }
    }

    static func subtitleTitle(_ track: TrackInfo, in tracks: [TrackInfo], locale: Locale = .current) -> String {
        title(track, in: tracks, locale: locale) { String(localized: "Subtitle Track \($0)", in: locale) }
    }

    private static func title(
        _ track: TrackInfo, in tracks: [TrackInfo], locale: Locale, numbered: (Int) -> String
    ) -> String {
        guard isUntitled(track) else { return track.name }
        let language = languageName(track.language, locale: locale)
        let peers = tracks.filter {
            language == nil
                ? !$0.isExternal : isUntitled($0) && languageName($0.language, locale: locale) == language
        }
        let number = (peers.firstIndex { $0.id == track.id } ?? 0) + 1
        guard let language else { return numbered(number) }
        return peers.count > 1 ? "\(language) \(number)" : language
    }

    /// 没有标题时 `name` 是引擎自己拼的，引擎的 `sourceTitle` 读不到，只能精确匹配这两种拼法。
    private static func isUntitled(_ track: TrackInfo) -> Bool {
        !track.isExternal
            && ["\((track.language ?? "").uppercased()) (\(track.codec))", "Track \(track.id) (\(track.codec))"]
                .contains(track.name)
    }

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
