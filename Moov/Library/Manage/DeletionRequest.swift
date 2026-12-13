import Foundation

struct DeletionRequest {
    let items: [URL]
    let videos: Int
    let subtitles: Int
    let folders: Int
    /// 多选从工具栏发起，`anchor` 为 nil。
    var anchor: URL? = nil

    var counts: LibraryFiles.Counts { (videos, subtitles, folders) }

    func title(locale: Locale = .current) -> String {
        guard folders == 0 else { return String(localized: "Delete \(items.count) items?", in: locale) }
        return subtitles == 0
            ? String(localized: "Delete \(videos) videos?", in: locale)
            : String(localized: "Delete \(videos) videos and \(subtitles) matching subtitles?", in: locale)
    }

    func message(locale: Locale = .current) -> String {
        guard folders > 0, videos > 0 else { return String(localized: "This can't be undone.", in: locale) }
        return subtitles == 0
            ? String(localized: "Includes \(videos) videos. This can't be undone.", in: locale)
            : String(
                localized: "Includes \(videos) videos and \(subtitles) matching subtitles. This can't be undone.",
                in: locale)
    }
}
