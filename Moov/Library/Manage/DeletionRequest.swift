import Foundation

/// 待确认的删除和确认框文案（PRD 4.3）。数量来自 `LibraryFiles.counts(for:)`：
/// `videos` 含所选文件夹里的视频，`subtitles` 只算所选视频名下一起删除的字幕。
struct DeletionRequest {
    let items: [URL]
    let videos: Int
    let subtitles: Int
    let folders: Int
    /// 发起删除的那一行；多选工具栏发起时为 nil。确认框挂在对应的视图上，见 `deletionConfirmation`。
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
