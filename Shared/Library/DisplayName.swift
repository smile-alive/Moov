import Foundation

/// 系统弹窗和导航标题无法指定截断位置。保留首尾能同时显示片名和集数。
nonisolated enum DisplayName {
    /// 按字符数截断。若长中文名仍然溢出，改按显示宽度计算。
    static func truncated(_ name: String, limit: Int = 60) -> String {
        precondition(limit >= 3, "limit must leave room for both ends")
        guard name.count > limit else { return name }
        let kept = limit - 1
        let head = kept / 2
        return "\(name.prefix(head))…\(name.suffix(kept - head))"
    }
}
