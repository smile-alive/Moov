import Foundation

/// 片库文件管理拒绝执行或没能完成的操作。文件系统本身的失败直接抛 `FileManager` 的错误。
enum LibraryError: Error, Equatable {
    /// 导入、打开在后台时被系统中止（后台时间用完），本批已全部撤回。用户取消抛的是 `CancellationError`。
    case importInterrupted
    /// 去首尾空白后为空、含 "/" 或以 "." 开头。
    case invalidName
    /// 重命名的目标已被占用（视频本身或它的某个字幕）。
    case nameTaken(URL)
    /// 把文件夹移到它自身或它的子孙里。
    case moveIntoItself(URL)
    /// 冲突策略为 `.fail` 时，目标文件夹里已有同名项的待移动项。
    case conflict([URL])
    /// 待操作项是正在播放的视频（关联值）或包含它的文件夹（PRD 4.3）。
    case playing(URL)
    case changedSinceConfirmation
}

extension LibraryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .importInterrupted:
            String(localized: "The system stopped Moov in the background before the files finished copying. Try again.")
        case .invalidName: String(localized: "Names can't be empty, contain “/”, or start with “.”.")
        case .nameTaken(let url): String(localized: "“\(DisplayName.truncated(url.lastPathComponent))” already exists.")
        case .moveIntoItself: String(localized: "A folder can't be moved into itself or one of its subfolders.")
        case .conflict: String(localized: "An item with the same name already exists in the destination.")
        case .playing(let url):
            String(
                localized:
                    "“\(DisplayName.truncated(url.lastPathComponent))” is playing and can't be deleted, moved, or renamed."
            )
        case .changedSinceConfirmation:
            String(localized: "These items changed after you confirmed. Nothing was deleted. Try again.")
        }
    }
}
