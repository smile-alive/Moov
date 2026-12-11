import Foundation

/// 播放记录的值拷贝，给片库列表用：存在 `@State` 里不会读到已删除的 SwiftData 对象。
struct PlaybackSnapshot: Equatable, Sendable {
    let position: Double
    let duration: Double
    let updatedAt: Date
}
