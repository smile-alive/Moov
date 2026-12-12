import AetherEngine
import SwiftUI

/// 推入式设置页。片库的 NavigationStack 按 `LibraryRoute.settings` 推入，下一级字幕样式页也走 `LibraryRoute`。
struct SettingsView: View {
    let engine: AetherEngine

    @AppStorage(PlayerSettings.Key.doubleTapSkipSeconds) private var skipSeconds = PlayerSettings.Default
        .doubleTapSkipSeconds
    @AppStorage(PlayerSettings.Key.hardwareDecoding) private var hardwareDecoding = PlayerSettings.Default
        .hardwareDecoding
    @AppStorage(PlayerSettings.Key.backgroundAudio) private var backgroundAudio = PlayerSettings.Default.backgroundAudio
    @AppStorage(PlayerSettings.Key.pictureInPictureOnLeave) private var pictureInPictureOnLeave =
        PlayerSettings.Default.pictureInPictureOnLeave
    @AppStorage(PlayerSettings.Key.subtitleFontScale) private var fontScale = PlayerSettings.Default.subtitleFontScale
    @AppStorage(PlayerSettings.Key.subtitleOutline) private var outline = PlayerSettings.Default.subtitleOutline
    @AppStorage(PlayerSettings.Key.subtitleUsesSystemStyle) private var usesSystemStyle =
        PlayerSettings.Default.subtitleUsesSystemStyle
    // 语言偏好存的是 [String]，@AppStorage 不支持，用 @State 镜像并在变化时写回。
    @State private var subtitleLanguage = LanguageOption.selection(from: PlayerSettings.preferredSubtitleLanguages())
    @State private var audioLanguage = LanguageOption.selection(from: PlayerSettings.preferredAudioLanguages())

    init(engine: AetherEngine) {
        self.engine = engine
    }

    var body: some View {
        Form {
            playbackSection
            languageSection
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: backgroundAudio) { _, enabled in
            engine.backgroundPlaybackEnabled = enabled
        }
        .onChange(of: subtitleLanguage) { _, code in
            UserDefaults.standard.set(
                LanguageOption.stored(from: code), forKey: PlayerSettings.Key.preferredSubtitleLanguages)
        }
        .onChange(of: audioLanguage) { _, code in
            UserDefaults.standard.set(
                LanguageOption.stored(from: code), forKey: PlayerSettings.Key.preferredAudioLanguages)
        }
    }

    private var playbackSection: some View {
        Section {
            Picker("Double-Tap Skip", selection: $skipSeconds) {
                ForEach(PlayerSettings.doubleTapSkipOptions, id: \.self) { seconds in
                    Text("\(seconds) seconds").tag(seconds)
                }
            }
            Toggle("Hardware Decoding", isOn: $hardwareDecoding)
            Toggle("Background Audio", isOn: $backgroundAudio)
            Toggle("Picture in Picture When Leaving the App", isOn: $pictureInPictureOnLeave)
        } header: {
            Text("Playback")
        } footer: {
            Text("Hardware decoding takes effect the next time you open a video.")
        }
    }

    private var languageSection: some View {
        Section {
            Picker("Preferred Subtitle Language", selection: $subtitleLanguage) {
                ForEach(LanguageOption.codes, id: \.self) { code in
                    Text(verbatim: LanguageOption.name(for: code)).tag(code)
                }
            }
            .pickerStyle(.navigationLink)
            Picker("Preferred Audio Language", selection: $audioLanguage) {
                Text("Original Audio").tag(LanguageOption.unspecified)
                ForEach(LanguageOption.codes, id: \.self) { code in
                    Text(verbatim: LanguageOption.name(for: code)).tag(code)
                }
            }
            .pickerStyle(.navigationLink)
            NavigationLink(value: LibraryRoute.subtitleStyle) {
                LabeledContent("Subtitle Style") {
                    Text(
                        verbatim: SubtitleStyleSummary.text(
                            fontScale: fontScale, outline: outline, usesSystemStyle: usesSystemStyle))
                }
            }
        } header: {
            Text("Subtitles & Audio")
        } footer: {
            Text(
                "Subtitle style only applies to plain-text subtitles such as SRT and VTT. ASS subtitles use the default style."
            )
        }
    }
}
