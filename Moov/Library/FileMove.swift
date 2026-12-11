import Foundation

/// 一个视频或文件夹被移动或改名，调用方据此同步播放记录（`PlaybackStore.moved(from:to:renamedSubtitleKey:)`）。
struct FileMove: Hashable, Sendable {
    let from: URL
    let to: URL
}
