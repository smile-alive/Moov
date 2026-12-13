import Foundation

/// 引擎每次加载都会重新分配外挂字幕的轨道 ID，因此按文件名保存选择。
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
        // 文件名也可能包含冒号。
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
