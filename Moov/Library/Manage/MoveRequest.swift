import Foundation

/// 待移动的一批项目。作为 `sheet(item:)` 的值，Sheet 的内容总是拿到弹出时的这一批。
struct MoveRequest: Identifiable {
    let id = UUID()
    let items: [URL]
}
