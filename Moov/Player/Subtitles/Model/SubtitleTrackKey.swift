import Foundation

/// 保存在 `PlaybackRecord.subtitleKey` 里的字幕选择标识。
/// 不能直接存 track id，因为外挂字幕的 id 每次加载都会重新分配。
enum SubtitleTrackKey: Equatable {
    case off
    case external(fileName: String)
    case embedded(streamIndex: Int)

    init?(rawValue: String) {
        if rawValue == "off" {
            self = .off
            return
        }
        guard let colon = rawValue.firstIndex(of: ":") else { return nil }
        let value = String(rawValue[rawValue.index(after: colon)...])
        switch rawValue[..<colon] {
        // 文件名本身可能含 ":"，所以只按第一个冒号区分类型。
        case "external" where !value.isEmpty:
            self = .external(fileName: value)
        case "embedded":
            guard let index = Int(value) else { return nil }
            self = .embedded(streamIndex: index)
        default:
            return nil
        }
    }

    var rawValue: String {
        switch self {
        case .off: "off"
        case .external(let fileName): "external:\(fileName)"
        case .embedded(let streamIndex): "embedded:\(streamIndex)"
        }
    }

    /// 视频从 `from` 移动或改名到 `to` 后它记住的字幕 key。外挂字幕跟着视频改名
    /// （`SubtitleMatcher.renamedSubtitle`），其余原样返回。传给 `PlaybackStore.moved`。
    static func afterMove(_ rawValue: String, from: URL, to: URL) -> String {
        guard case .external(let fileName)? = SubtitleTrackKey(rawValue: rawValue),
            let renamed = SubtitleMatcher.renamedSubtitle(
                fileName,
                from: from.deletingPathExtension().lastPathComponent,
                to: to.deletingPathExtension().lastPathComponent)
        else { return rawValue }
        return SubtitleTrackKey.external(fileName: renamed).rawValue
    }
}
