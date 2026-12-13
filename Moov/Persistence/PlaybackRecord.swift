import Foundation
import SwiftData

@Model final class PlaybackRecord {
    /// 用相对路径保存记录，容器路径变化后仍能找到文件。
    @Attribute(.unique) var relativePath: String
    var position: Double
    var duration: Double
    var updatedAt: Date
    /// `nil` 表示从未选择，`off` 表示用户明确关闭字幕。
    var subtitleKey: String?
    var subtitleOffset: Double
    /// 同路径文件大小变化时作废记录。旧记录没有大小，保留进度并在下次打开时补齐。
    var fileSize: Int64?

    init(relativePath: String) {
        self.relativePath = relativePath
        position = 0
        duration = 0
        updatedAt = .now
        subtitleKey = nil
        subtitleOffset = 0
        fileSize = nil
    }
}
