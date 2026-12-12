import AetherEngine
import Foundation

/// 播放器偏好的 UserDefaults key 和默认值。View 通过
/// `@AppStorage(PlayerSettings.Key.x) var x = PlayerSettings.Default.x` 读取，model 通过 `UserDefaults` 读取。
/// 设置页（`SettingsView`）负责编辑这些偏好。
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
    }

    /// 设置页可选的双击跳转秒数，必须包含 `Default.doubleTapSkipSeconds`。
    static let doubleTapSkipOptions = [5, 10, 15]

    /// 字号滑块的范围和步长，`SubtitleStyleSummary.Size` 按步长判断是否还在默认档。
    static let subtitleFontScaleRange = 0.5...2.0
    static let subtitleFontScaleStep = 0.1

    /// 启动时调用一次，这样直接读 `UserDefaults` 也能拿到默认值。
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
        ])
    }

    static func doubleTapSkipSeconds(in defaults: UserDefaults = .standard) -> Int {
        defaults.integer(forKey: Key.doubleTapSkipSeconds)
    }

    /// 回到桌面时让系统自动开启画中画。
    static func pictureInPictureOnLeave(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: Key.pictureInPictureOnLeave)
    }

    /// 关闭硬件解码时强制走软解；开启时交给引擎按编码和设备能力自动选择。
    static func decodePath(hardwareDecoding: Bool) -> DecodePath {
        hardwareDecoding ? .automatic : .software
    }

    static func decodePath(in defaults: UserDefaults = .standard) -> DecodePath {
        decodePath(hardwareDecoding: defaults.bool(forKey: Key.hardwareDecoding))
    }

    /// `@AppStorage` 存不了 `[String]`，所以两个语言列表在这里读取。
    static func preferredSubtitleLanguages(in defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: Key.preferredSubtitleLanguages) ?? Default.preferredSubtitleLanguages
    }

    static func preferredAudioLanguages(in defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: Key.preferredAudioLanguages) ?? Default.preferredAudioLanguages
    }
}
