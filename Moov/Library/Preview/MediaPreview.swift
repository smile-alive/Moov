import UIKit

/// 一个视频生成完的缩略图和媒体信息。`thumbnail` 为 nil 表示取帧失败，显示占位图标，不再重试。
struct MediaPreview {
    let info: MediaInfo
    let thumbnail: UIImage?
}
