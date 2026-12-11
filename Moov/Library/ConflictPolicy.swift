import Foundation

/// 移动时目标文件夹已有同名项怎么办（PRD 4.3）。两种都不覆盖已有文件。
enum ConflictPolicy: Sendable {
    /// 整组改用加序号的新名字（`Movie 2.mkv`、`Movie 2.zh.srt`）。
    case keepBoth
    /// 抛 `LibraryError.conflict`，什么都不动。
    case fail
}
