import Foundation

enum SubtitleSelectionPolicy {
    enum Choice: Equatable {
        /// 保持引擎已激活的轨道（没有轨道时就什么都不选）。
        case keep
        case off
        case track(Int)
    }

    /// 已保存的选择优先，包括明确选的「关闭」。没有保存（或保存的文件已不存在）时，
    /// 沿用引擎按语言匹配的结果；没匹配到就依次退到第一条外挂轨道、第一条内嵌轨道。
    static func initialChoice(saved: String?, activeID: Int?, tracks: [SubtitleModel.TrackItem]) -> Choice {
        if let saved, let key = SubtitleTrackKey(rawValue: saved) {
            if key == .off { return .off }
            if let track = tracks.first(where: { $0.key == key }) { return .track(track.id) }
        }
        if activeID != nil { return .keep }
        guard let track = tracks.first(where: \.isExternal) ?? tracks.first else { return .keep }
        return .track(track.id)
    }

    /// 用户在面板里选了 `trackID`（nil 是「关闭」）之后要保存的 key；轨道已不在列表里时 nil，什么都不做。
    static func persistedKey(forTrackID trackID: Int?, tracks: [SubtitleModel.TrackItem]) -> SubtitleTrackKey? {
        guard let trackID else { return .off }
        return tracks.first { $0.id == trackID }?.key
    }
}
