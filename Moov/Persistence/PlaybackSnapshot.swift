import Foundation

/// 播放记录的值拷贝，供片库列表存进 `@State`，避免读到已删除的 SwiftData 对象。
struct PlaybackSnapshot: Equatable, Sendable {
    let position: Double
    let duration: Double
    let updatedAt: Date
}
