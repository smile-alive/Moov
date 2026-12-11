import Foundation
import Testing

@testable import Moov

struct SubtitleTrackKeyTests {
    private func track(_ id: Int, key: SubtitleTrackKey, external: Bool) -> SubtitleModel.TrackItem {
        SubtitleModel.TrackItem(
            id: id, key: key, title: key.rawValue, detail: "", isExternal: external, isBitmap: false, isASS: false)
    }

    @Test func rawValuesRoundTrip() {
        let keys: [SubtitleTrackKey] = [.off, .external(fileName: "Movie.zh.srt"), .embedded(streamIndex: 3)]
        for key in keys {
            #expect(SubtitleTrackKey(rawValue: key.rawValue) == key)
        }
        #expect(SubtitleTrackKey.external(fileName: "Movie.srt").rawValue == "external:Movie.srt")
        #expect(SubtitleTrackKey.embedded(streamIndex: 3).rawValue == "embedded:3")
    }

    @Test func fileNameMayContainColons() {
        #expect(SubtitleTrackKey(rawValue: "external:a:b.srt") == .external(fileName: "a:b.srt"))
    }

    @Test func malformedValuesAreRejected() {
        for raw in ["", "on", "external:", "embedded:", "embedded:x", "embedded:1.5", "other:1", "off:1"] {
            #expect(SubtitleTrackKey(rawValue: raw) == nil)
        }
    }

    @Test func externalChoiceFollowsARenamedVideo() {
        let from = URL(filePath: "/Films/Movie.mkv")
        let to = URL(filePath: "/Films/New.mkv")
        #expect(SubtitleTrackKey.afterMove("external:Movie.zh.srt", from: from, to: to) == "external:New.zh.srt")
        #expect(SubtitleTrackKey.afterMove("external:Other.srt", from: from, to: to) == "external:Other.srt")
        #expect(SubtitleTrackKey.afterMove("embedded:2", from: from, to: to) == "embedded:2")
        #expect(SubtitleTrackKey.afterMove("off", from: from, to: to) == "off")
        // 只换了目录、没改名时 key 不变。
        #expect(
            SubtitleTrackKey.afterMove("external:Movie.srt", from: from, to: URL(filePath: "/Shows/Movie.mkv"))
                == "external:Movie.srt")
    }

    @Test func chosenTrackBecomesThePersistedKey() {
        let tracks = [
            track(1, key: .embedded(streamIndex: 1), external: false),
            track(100_000, key: .external(fileName: "A.srt"), external: true),
        ]
        #expect(SubtitleSelectionPolicy.persistedKey(forTrackID: nil, tracks: tracks) == .off)
        #expect(SubtitleSelectionPolicy.persistedKey(forTrackID: 1, tracks: tracks) == .embedded(streamIndex: 1))
        #expect(
            SubtitleSelectionPolicy.persistedKey(forTrackID: 100_000, tracks: tracks) == .external(fileName: "A.srt"))
        // 会话刚切换导致轨道已经不在列表里时，什么都不保存。
        #expect(SubtitleSelectionPolicy.persistedKey(forTrackID: 7, tracks: tracks) == nil)
    }

    @Test func codecClassification() {
        #expect(SubtitleCodec.isBitmap("pgssub"))
        #expect(SubtitleCodec.isBitmap("hdmv_pgs_subtitle"))
        #expect(SubtitleCodec.isBitmap("dvd_subtitle"))
        #expect(SubtitleCodec.isBitmap("dvbsub"))
        #expect(!SubtitleCodec.isBitmap("subrip"))
        #expect(!SubtitleCodec.isBitmap("ass"))
        #expect(SubtitleCodec.isASS("ass"))
        #expect(SubtitleCodec.isASS("SSA"))
        #expect(!SubtitleCodec.isASS("subrip"))
        #expect(SubtitleCodec.label("subrip") == "SRT")
        #expect(SubtitleCodec.label("pgssub") == "PGS")
        #expect(SubtitleCodec.label("mov_text") == "MOV_TEXT")
    }

    /// 选择存进 `PlaybackRecord.subtitleKey`，下次加载时读回；外挂轨道的 id 每次加载都会变。
    @Test func savedSelectionComesBackInTheNextSession() throws {
        let first = [
            track(1, key: .embedded(streamIndex: 1), external: false),
            track(100_000, key: .external(fileName: "A.srt"), external: true),
        ]
        let second = [
            track(1, key: .embedded(streamIndex: 1), external: false),
            track(100_003, key: .external(fileName: "A.srt"), external: true),
        ]
        let cases: [(chosen: Int, expected: SubtitleSelectionPolicy.Choice)] = [
            (100_000, .track(100_003)), (1, .track(1)),
        ]
        for (chosen, expected) in cases {
            let saved = try #require(SubtitleSelectionPolicy.persistedKey(forTrackID: chosen, tracks: first)).rawValue
            #expect(SubtitleSelectionPolicy.initialChoice(saved: saved, activeID: nil, tracks: second) == expected)
        }
        let off = try #require(SubtitleSelectionPolicy.persistedKey(forTrackID: nil, tracks: first)).rawValue
        #expect(SubtitleSelectionPolicy.initialChoice(saved: off, activeID: 1, tracks: second) == .off)
    }

    @Test func savedChoiceWins() {
        let tracks = [
            track(1, key: .embedded(streamIndex: 1), external: false),
            track(100_000, key: .external(fileName: "A.srt"), external: true),
        ]
        #expect(
            SubtitleSelectionPolicy.initialChoice(saved: "embedded:1", activeID: 100_000, tracks: tracks) == .track(1))
        #expect(SubtitleSelectionPolicy.initialChoice(saved: "off", activeID: 100_000, tracks: tracks) == .off)
    }

    @Test func missingSavedTrackActsAsNeverChosen() {
        let tracks = [track(1, key: .embedded(streamIndex: 1), external: false)]
        #expect(SubtitleSelectionPolicy.initialChoice(saved: "external:Gone.srt", activeID: 1, tracks: tracks) == .keep)
        #expect(SubtitleSelectionPolicy.initialChoice(saved: "garbage", activeID: nil, tracks: tracks) == .track(1))
    }

    @Test func languageMatchIsKeptWhenNothingWasChosen() {
        let tracks = [
            track(100_000, key: .external(fileName: "A.srt"), external: true),
            track(2, key: .embedded(streamIndex: 2), external: false),
        ]
        #expect(SubtitleSelectionPolicy.initialChoice(saved: nil, activeID: 2, tracks: tracks) == .keep)
    }

    @Test func fallbackPrefersExternalThenEmbedded() {
        let embedded = track(2, key: .embedded(streamIndex: 2), external: false)
        let external = track(100_001, key: .external(fileName: "B.srt"), external: true)
        #expect(
            SubtitleSelectionPolicy.initialChoice(saved: nil, activeID: nil, tracks: [embedded, external])
                == .track(100_001))
        #expect(SubtitleSelectionPolicy.initialChoice(saved: nil, activeID: nil, tracks: [embedded]) == .track(2))
        #expect(SubtitleSelectionPolicy.initialChoice(saved: nil, activeID: nil, tracks: []) == .keep)
    }
}
