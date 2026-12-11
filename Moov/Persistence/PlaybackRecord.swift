import Foundation
import SwiftData

@Model final class PlaybackRecord {
    /// 相对 Documents 的路径，重装后容器路径变了，key 仍然有效。
    @Attribute(.unique) var relativePath: String
    var position: Double
    /// 与 `position` 一起保存；引擎还不知道时长时，续播规则就要用它。
    var duration: Double
    var updatedAt: Date
    /// nil 表示从未选择；其余取值："off"、"external:<file name>"、"embedded:<stream index>"。
    var subtitleKey: String?
    var subtitleOffset: Double
    /// 记录所属文件的字节数，同一路径换成了另一个文件时据此作废记录。
    /// nil 是加这个字段之前写下的记录，照常沿用；可选属性让旧数据库走轻量迁移直接打开。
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
