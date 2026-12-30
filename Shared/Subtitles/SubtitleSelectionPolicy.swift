import Foundation

enum SubtitleSelectionPolicy {
    enum Choice: Equatable {
        case keep
        case off
        case track(Int)
    }

    static func initialChoice(saved: String?, activeID: Int?, tracks: [SubtitleModel.TrackItem]) -> Choice {
        if let saved, let key = SubtitleTrackKey(rawValue: saved) {
            if key == .off { return .off }
            if let track = tracks.first(where: { $0.key == key }) { return .track(track.id) }
        }
        if activeID != nil { return .keep }
        guard let track = tracks.first(where: \.isExternal) ?? tracks.first else { return .keep }
        return .track(track.id)
    }

    static func persistedKey(forTrackID trackID: Int?, tracks: [SubtitleModel.TrackItem]) -> SubtitleTrackKey? {
        guard let trackID else { return .off }
        return tracks.first { $0.id == trackID }?.key
    }
}
