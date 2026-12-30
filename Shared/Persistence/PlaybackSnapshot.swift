import Foundation

/// 列表只保留值快照，以免 SwiftUI 读取已删除的 SwiftData 对象。
struct PlaybackSnapshot: Equatable, Sendable {
    let position: Double
    let duration: Double
    let updatedAt: Date
}
