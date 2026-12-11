import Foundation

/// 片库 NavigationStack 的路径元素。路径里有 `.video` 时就在播放，缩略图任务据此暂停。
enum LibraryRoute: Hashable {
    case folder(URL)
    case video(VideoFile)
    case settings
    case subtitleStyle

    /// 正在播放的视频，播放页总在路径末尾。
    static func playing(in path: [LibraryRoute]) -> URL? {
        if case .video(let file)? = path.last { file.url } else { nil }
    }

    /// 截掉第一个播放页之后的路径。快速连点同一行会推入两个播放页，它们共用一个 engine，后推入的会让前一个卡在加载。
    static func endingAtPlayer(_ path: [LibraryRoute]) -> [LibraryRoute] {
        guard let index = path.firstIndex(where: { if case .video = $0 { true } else { false } }) else { return path }
        return Array(path[...index])
    }
}
