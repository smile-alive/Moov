import Foundation

/// 放进系统 Alert 和导航标题的文件名、文件夹名。这些地方的文字没法设行数和截断方式，
/// 所以先在字符串上截掉中间，保留开头和结尾的集数、扩展名。
enum DisplayName {
    /// 超过 `limit` 个字符时只留首尾，中间换成「…」，结果正好 `limit` 个字符。
    /// shortcut: 按字符数而不是显示宽度截断，全是中文的名字会比英文名显得长；有人觉得不协调时改成按宽度估算。
    static func truncated(_ name: String, limit: Int = 60) -> String {
        precondition(limit >= 3, "limit must leave room for both ends")
        guard name.count > limit else { return name }
        let kept = limit - 1
        // 结尾多留一个字符，因为集数和扩展名在结尾。
        let head = kept / 2
        return "\(name.prefix(head))…\(name.suffix(kept - head))"
    }
}
