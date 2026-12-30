import AetherEngine
import Foundation
import Testing

@testable import Moov

struct SettingsTests {
    private func makeDefaults() -> UserDefaults {
        let suite = "SettingsTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func hardwareDecodingMapsToDecodePath() {
        #expect(PlayerSettings.decodePath(hardwareDecoding: true) == .automatic)
        #expect(PlayerSettings.decodePath(hardwareDecoding: false) == .software)
    }

    @Test func decodePathReadsStoredValueAndDefaultsToAutomatic() {
        let defaults = makeDefaults()
        PlayerSettings.registerDefaults(in: defaults)
        #expect(PlayerSettings.decodePath(in: defaults) == .automatic)
        defaults.set(false, forKey: PlayerSettings.Key.hardwareDecoding)
        #expect(PlayerSettings.decodePath(in: defaults) == .software)
    }

    @Test func pictureInPictureOnLeaveDefaultsToOn() {
        let defaults = makeDefaults()
        PlayerSettings.registerDefaults(in: defaults)
        #expect(PlayerSettings.pictureInPictureOnLeave(in: defaults))
        defaults.set(false, forKey: PlayerSettings.Key.pictureInPictureOnLeave)
        #expect(!PlayerSettings.pictureInPictureOnLeave(in: defaults))
    }

    @Test func opensInLandscapeReadsStoredValueAndDefaultsToOff() {
        let defaults = makeDefaults()
        PlayerSettings.registerDefaults(in: defaults)
        #expect(!PlayerSettings.opensInLandscape(in: defaults))
        defaults.set(true, forKey: PlayerSettings.Key.opensInLandscape)
        #expect(PlayerSettings.opensInLandscape(in: defaults))
    }

    @Test func doubleTapSkipSecondsReadsStoredValueAndDefaultsToTen() {
        let defaults = makeDefaults()
        PlayerSettings.registerDefaults(in: defaults)
        #expect(PlayerSettings.doubleTapSkipSeconds(in: defaults) == 10)
        defaults.set(15, forKey: PlayerSettings.Key.doubleTapSkipSeconds)
        #expect(PlayerSettings.doubleTapSkipSeconds(in: defaults) == 15)
    }

    @Test func languageSelectionRoundTripsThroughStoredArray() {
        #expect(LanguageOption.stored(from: "ja") == ["ja"])
        #expect(LanguageOption.stored(from: LanguageOption.unspecified) == [])
        #expect(LanguageOption.selection(from: ["ja"]) == "ja")
        #expect(LanguageOption.selection(from: []) == LanguageOption.unspecified)
        #expect(LanguageOption.selection(from: ["en", "zh"]) == "en")
    }

    @Test func defaultLanguagesAreInTheList() {
        #expect(LanguageOption.codes.contains(PlayerSettings.Default.preferredSubtitleLanguages[0]))
        #expect(LanguageOption.codes.count == Set(LanguageOption.codes).count)
    }

    @Test func languageNamesAreLocalized() {
        #expect(LanguageOption.name(for: "zh", locale: Locale(identifier: "zh-Hans")) == "中文")
        #expect(LanguageOption.name(for: "ja", locale: Locale(identifier: "en")) == "Japanese")
    }

    @Test func defaultsFallInsideTheirChoices() {
        #expect(PlayerSettings.doubleTapSkipOptions.contains(PlayerSettings.Default.doubleTapSkipSeconds))
        #expect(PlayerSettings.subtitleFontScaleRange.contains(PlayerSettings.Default.subtitleFontScale))
    }

    @Test func subtitleSizeBuckets() {
        #expect(SubtitleStyleSummary.Size(fontScale: 0.5) == .small)
        #expect(SubtitleStyleSummary.Size(fontScale: 0.9) == .small)
        #expect(SubtitleStyleSummary.Size(fontScale: 1.0) == .medium)
        #expect(SubtitleStyleSummary.Size(fontScale: 1.1) == .large)
        #expect(SubtitleStyleSummary.Size(fontScale: 2.0) == .large)
    }

    @Test func summaryJoinsSizeAndOutline() {
        let summary = SubtitleStyleSummary.text(fontScale: 1.0, outline: true, usesSystemStyle: false)
        #expect(summary.contains(" · "))
        #expect(summary != SubtitleStyleSummary.text(fontScale: 1.0, outline: false, usesSystemStyle: false))
        #expect(summary != SubtitleStyleSummary.text(fontScale: 1.5, outline: true, usesSystemStyle: false))
    }

    @Test func summaryFollowsGivenLocale() {
        func text(_ identifier: String, system: Bool = false) -> String {
            SubtitleStyleSummary.text(
                fontScale: 1.0, outline: true, usesSystemStyle: system, locale: Locale(identifier: identifier))
        }
        #expect(text("zh-Hans") == "中 · 描边")
        #expect(text("en") == "Medium · Outline")
        #expect(text("zh-Hans", system: true) == "跟随系统")
    }

    @Test func summaryIgnoresOwnStyleWhenFollowingSystem() {
        let a = SubtitleStyleSummary.text(fontScale: 1.0, outline: true, usesSystemStyle: true)
        let b = SubtitleStyleSummary.text(fontScale: 1.5, outline: false, usesSystemStyle: true)
        #expect(a == b)
        #expect(!a.contains(" · "))
    }
}
