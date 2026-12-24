import AetherEngine
import Foundation

enum PlayerSettings {
    enum Key {
        static let doubleTapSkipSeconds = "player.doubleTapSkipSeconds"
        static let preferredSubtitleLanguages = "player.preferredSubtitleLanguages"
        static let preferredAudioLanguages = "player.preferredAudioLanguages"
        static let subtitleFontScale = "player.subtitleFontScale"
        static let subtitleOutline = "player.subtitleOutline"
        static let subtitleUsesSystemStyle = "player.subtitleUsesSystemStyle"
        static let subtitleBottomMargin = "player.subtitleBottomMargin"
        static let backgroundAudio = "player.backgroundAudio"
        static let pictureInPictureOnLeave = "player.pictureInPictureOnLeave"
        static let hardwareDecoding = "player.hardwareDecoding"
        static let opensInLandscape = "player.opensInLandscape"
    }

    enum Default {
        static let doubleTapSkipSeconds = 10
        static let preferredSubtitleLanguages = ["zh"]
        static let preferredAudioLanguages: [String] = []
        static let subtitleFontScale = 1.0
        static let subtitleOutline = true
        static let subtitleUsesSystemStyle = true
        static let subtitleBottomMargin = 24.0
        static let backgroundAudio = true
        static let pictureInPictureOnLeave = true
        static let hardwareDecoding = true
        static let opensInLandscape = false
    }

    static let doubleTapSkipOptions = [5, 10, 15]

    static let subtitleFontScaleRange = 0.5...2.0
    static let subtitleFontScaleStep = 0.1

    static func registerDefaults(in defaults: UserDefaults = .standard) {
        defaults.register(defaults: [
            Key.doubleTapSkipSeconds: Default.doubleTapSkipSeconds,
            Key.preferredSubtitleLanguages: Default.preferredSubtitleLanguages,
            Key.preferredAudioLanguages: Default.preferredAudioLanguages,
            Key.subtitleFontScale: Default.subtitleFontScale,
            Key.subtitleOutline: Default.subtitleOutline,
            Key.subtitleUsesSystemStyle: Default.subtitleUsesSystemStyle,
            Key.subtitleBottomMargin: Default.subtitleBottomMargin,
            Key.backgroundAudio: Default.backgroundAudio,
            Key.pictureInPictureOnLeave: Default.pictureInPictureOnLeave,
            Key.hardwareDecoding: Default.hardwareDecoding,
            Key.opensInLandscape: Default.opensInLandscape,
        ])
    }

    static func opensInLandscape(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: Key.opensInLandscape)
    }

    static func doubleTapSkipSeconds(in defaults: UserDefaults = .standard) -> Int {
        defaults.integer(forKey: Key.doubleTapSkipSeconds)
    }

    static func pictureInPictureOnLeave(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: Key.pictureInPictureOnLeave)
    }

    static func decodePath(hardwareDecoding: Bool) -> DecodePath {
        hardwareDecoding ? .automatic : .software
    }

    static func decodePath(in defaults: UserDefaults = .standard) -> DecodePath {
        decodePath(hardwareDecoding: defaults.bool(forKey: Key.hardwareDecoding))
    }

    static func preferredSubtitleLanguages(in defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: Key.preferredSubtitleLanguages) ?? Default.preferredSubtitleLanguages
    }

    static func preferredAudioLanguages(in defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: Key.preferredAudioLanguages) ?? Default.preferredAudioLanguages
    }
}
