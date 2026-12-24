import Foundation

enum LibraryRoute: Hashable {
    case folder(URL)
    case video(VideoFile)
    case settings
    case subtitleStyle

    static func playing(in path: [LibraryRoute]) -> URL? {
        if case .video(let file)? = path.last { file.url } else { nil }
    }

    /// 快速连点可能推入两个播放页，争用同一个引擎。
    static func endingAtPlayer(_ path: [LibraryRoute]) -> [LibraryRoute] {
        guard let index = path.firstIndex(where: { if case .video = $0 { true } else { false } }) else { return path }
        return Array(path[...index])
    }
}
