import Foundation
import Testing

@testable import Moov

struct SubtitleMatcherTests {
    private let dir = URL(filePath: "/library/movies", directoryHint: .isDirectory)

    private func file(_ name: String, in directory: URL? = nil) -> URL {
        (directory ?? dir).appending(path: name)
    }

    @Test func matchesExactAndTaggedNames() {
        let video = file("Movie.2024.mkv")
        let candidates = [
            file("Movie.2024.srt"),
            file("Movie.2024.zh.ass"),
            file("Movie.2024.chs.SRT"),
            file("Other.srt"),
            file("Movie.2024.mkv"),
            file("Movie.2024-extras.srt"),
            file("movie.2024.srt"),
        ]

        let matches = SubtitleMatcher.matches(for: video, among: candidates)

        #expect(matches.map(\.url.lastPathComponent) == ["Movie.2024.chs.SRT", "Movie.2024.srt", "Movie.2024.zh.ass"])
        #expect(matches.map(\.tag) == ["chs", nil, "zh"])
    }

    @Test func subtitleBelongsToTheVideoWithTheLongestName() {
        let candidates = [
            file("Movie.mkv"), file("Movie.Part2.mkv"), file("Movie.Part2.Extended.mp4"),
            file("Movie.srt"), file("Movie.zh.srt"),
            file("Movie.Part2.srt"), file("Movie.Part2.zh.srt"),
            file("Movie.Part2.Extended.srt"), file("Movie.Part2.Extended.en.ass"),
        ]
        func names(_ video: String) -> [String] {
            SubtitleMatcher.matches(for: file(video), among: candidates).map(\.url.lastPathComponent)
        }

        #expect(names("Movie.mkv") == ["Movie.srt", "Movie.zh.srt"])
        #expect(names("Movie.Part2.mkv") == ["Movie.Part2.srt", "Movie.Part2.zh.srt"])
        #expect(names("Movie.Part2.Extended.mp4") == ["Movie.Part2.Extended.en.ass", "Movie.Part2.Extended.srt"])
    }

    @Test func subtitleNamedAfterAVideoFileBelongsToThatVideo() {
        let candidates = [
            file("Movie.mkv"), file("Movie.mp4"),
            file("Movie.mkv.srt"), file("Movie.mp4.zh.srt"), file("Movie.zh.srt"),
        ]
        func matches(_ video: String) -> [SubtitleMatcher.Match] {
            SubtitleMatcher.matches(for: file(video), among: candidates)
        }

        #expect(matches("Movie.mkv").map(\.url.lastPathComponent) == ["Movie.mkv.srt", "Movie.zh.srt"])
        #expect(matches("Movie.mkv").map(\.tag) == [nil, "zh"])
        #expect(matches("Movie.mp4").map(\.url.lastPathComponent) == ["Movie.mp4.zh.srt", "Movie.zh.srt"])
        #expect(matches("Movie.mp4").map(\.tag) == ["zh", "zh"])
    }

    @Test func videoExtensionInASubtitleNameIgnoresCase() {
        let candidates = [file("Movie.MKV"), file("Movie.mp4"), file("Movie.mkv.srt"), file("Movie.MP4.zh.srt")]
        func matches(_ video: String) -> [SubtitleMatcher.Match] {
            SubtitleMatcher.matches(for: file(video), among: candidates)
        }

        #expect(matches("Movie.MKV").map(\.url.lastPathComponent) == ["Movie.mkv.srt"])
        #expect(matches("Movie.MKV").map(\.tag) == [nil])
        #expect(matches("Movie.mp4").map(\.url.lastPathComponent) == ["Movie.MP4.zh.srt"])
        #expect(matches("Movie.mp4").map(\.tag) == ["zh"])
    }

    @Test func longerVideoNameWinsOverVideoExtension() {
        let candidates = [file("Movie.mkv"), file("Movie.mkv.mp4"), file("Movie.mkv.srt")]

        #expect(SubtitleMatcher.matches(for: file("Movie.mkv"), among: candidates).isEmpty)
        #expect(SubtitleMatcher.matches(for: file("Movie.mkv.mp4"), among: candidates).map(\.tag) == [nil])
    }

    @Test func videosInOtherDirectoriesDoNotClaimSubtitles() {
        let other = URL(filePath: "/library/other", directoryHint: .isDirectory)
        let candidates = [file("Movie.Part2.mkv", in: other), file("Movie.Part2.srt")]

        let matches = SubtitleMatcher.matches(for: file("Movie.mkv"), among: candidates)

        #expect(matches.map(\.tag) == ["Part2"])
    }

    @Test func ignoresFilesInOtherDirectories() {
        let video = file("Movie.mkv")
        let other = URL(filePath: "/library/other", directoryHint: .isDirectory)

        let matches = SubtitleMatcher.matches(for: video, among: [file("Movie.srt", in: other)])

        #expect(matches.isEmpty)
    }

    @Test func mapsChineseReleaseTagsToLanguages() {
        #expect(SubtitleMatcher.language(forTag: "CHS") == "zh-Hans")
        #expect(SubtitleMatcher.language(forTag: "sc") == "zh-Hans")
        #expect(SubtitleMatcher.language(forTag: "cht") == "zh-Hant")
        #expect(SubtitleMatcher.language(forTag: "en") == "en")
        #expect(SubtitleMatcher.language(forTag: nil) == nil)
    }

    @Test func importCounterIsNotALanguage() {
        #expect(SubtitleMatcher.language(forTag: "2") == nil)
        #expect(SubtitleMatcher.language(forTag: "12") == nil)
    }

    @Test func importDestinationNumbersInsteadOfOverwriting() throws {
        let fileManager = FileManager.default
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let library = root.appending(path: "library", directoryHint: .isDirectory)
        let downloads = root.appending(path: "downloads", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: library, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }
        let video = library.appending(path: "Movie.2024.mkv")
        let picked = downloads.appending(path: "whatever.SRT")
        try Data("picked".utf8).write(to: picked)

        #expect(try SubtitleMatcher.importDestination(for: picked, video: video).lastPathComponent == "Movie.2024.srt")

        // 已有不同字幕占了原名，第二个名字也被占后，依次递增序号。
        try Data("other".utf8).write(to: library.appending(path: "Movie.2024.srt"))
        #expect(
            try SubtitleMatcher.importDestination(for: picked, video: video).lastPathComponent == "Movie.2024.2.srt")
        try Data("another".utf8).write(to: library.appending(path: "Movie.2024.2.srt"))
        #expect(
            try SubtitleMatcher.importDestination(for: picked, video: video).lastPathComponent == "Movie.2024.3.srt")

        // 已导入过的文件直接复用，不再复制。
        try fileManager.copyItem(at: picked, to: library.appending(path: "Movie.2024.3.srt"))
        #expect(
            try SubtitleMatcher.importDestination(for: picked, video: video).lastPathComponent == "Movie.2024.3.srt")
    }

    @Test func importDestinationSkipsNumbersThatNameAnotherVideo() throws {
        let fileManager = FileManager.default
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }
        let video = root.appending(path: "Movie.mkv")
        let picked = root.appending(path: "picked.srt")
        try Data("picked".utf8).write(to: picked)
        try Data("other".utf8).write(to: root.appending(path: "Movie.srt"))
        try Data().write(to: root.appending(path: "Movie.2.mkv"))

        let destination = try SubtitleMatcher.importDestination(for: picked, video: video)

        #expect(destination.lastPathComponent == "Movie.3.srt")
        try fileManager.copyItem(at: picked, to: destination)
        #expect(try SubtitleMatcher.matches(for: video).map(\.url.lastPathComponent) == ["Movie.3.srt", "Movie.srt"])
    }

    @Test func importDestinationStaysPrivateNextToASameNamedVideo() throws {
        let fileManager = FileManager.default
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }
        let video = root.appending(path: "Movie.mkv")
        let twin = root.appending(path: "Movie.mp4")
        let picked = root.appending(path: "Movie.mp4.srt")
        try Data().write(to: video)
        try Data().write(to: twin)
        try Data("picked".utf8).write(to: picked)

        let destination = try SubtitleMatcher.importDestination(for: picked, video: video)

        #expect(destination.lastPathComponent == "Movie.mkv.srt")
        try fileManager.copyItem(at: picked, to: destination)
        #expect(try SubtitleMatcher.matches(for: video).map(\.url.lastPathComponent) == ["Movie.mkv.srt"])
        #expect(try SubtitleMatcher.matches(for: twin).map(\.url.lastPathComponent) == ["Movie.mp4.srt"])
        #expect(try SubtitleMatcher.importDestination(for: picked, video: video).lastPathComponent == "Movie.mkv.srt")

        try Data("other".utf8).write(to: root.appending(path: "other.srt"))
        let second = try SubtitleMatcher.importDestination(for: root.appending(path: "other.srt"), video: video)
        #expect(second.lastPathComponent == "Movie.mkv.2.srt")
    }

    @Test func importDestinationReusesAnIdenticalSubtitleUnderAnyMatchingName() throws {
        let fileManager = FileManager.default
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let outside = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: outside, withIntermediateDirectories: true)
        defer {
            try? fileManager.removeItem(at: root)
            try? fileManager.removeItem(at: outside)
        }
        let video = root.appending(path: "Movie.mkv")
        let picked = outside.appending(path: "picked.srt")
        try Data().write(to: video)
        try Data().write(to: root.appending(path: "Movie.mp4"))
        try Data("same".utf8).write(to: picked)
        try Data("same".utf8).write(to: root.appending(path: "Movie.zh.srt"))

        #expect(try SubtitleMatcher.importDestination(for: picked, video: video).lastPathComponent == "Movie.zh.srt")

        // 同名视频自己的字幕不算这个视频已有的，内容相同也要另存一份。
        try fileManager.removeItem(at: root.appending(path: "Movie.zh.srt"))
        try Data("same".utf8).write(to: root.appending(path: "Movie.mp4.srt"))
        #expect(try SubtitleMatcher.importDestination(for: picked, video: video).lastPathComponent == "Movie.mkv.srt")
    }

    @Test func foldersWithASubtitleExtensionAreNotListed() throws {
        let fileManager = FileManager.default
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: root.appending(path: "Movie.srt"), withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }
        let video = root.appending(path: "Movie.mkv")
        let source = root.appending(path: "Source.srt")
        try Data().write(to: video)
        try Data("text".utf8).write(to: source)

        #expect(try SubtitleMatcher.matches(for: video).isEmpty)
        #expect(
            try SubtitleMatcher.importDestination(for: source, video: video).lastPathComponent == "Movie.2.srt")
    }

    @Test func identicalSubtitlesAreListedOnce() throws {
        let fileManager = FileManager.default
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let outside = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: outside, withIntermediateDirectories: true)
        defer {
            try? fileManager.removeItem(at: root)
            try? fileManager.removeItem(at: outside)
        }
        func write(_ content: String, to names: String...) throws {
            for name in names { try Data(content.utf8).write(to: root.appending(path: name)) }
        }
        func listed(for video: String) throws -> [String] {
            try SubtitleMatcher.matches(for: root.appending(path: video)).map(\.url.lastPathComponent)
        }

        // 两个同名视频各导入过一次、其中一个已删时，留自己名下的那份。
        try write("same", to: "Movie.mkv.srt", "Movie.mp4.srt")
        #expect(try listed(for: "Movie.mkv") == ["Movie.mkv.srt"])
        #expect(try listed(for: "Movie.mp4") == ["Movie.mp4.srt"])

        // 导入被隐藏的那份或它在别处的副本，得到的是列出来的那份。
        let copy = outside.appending(path: "copy.srt")
        try Data("same".utf8).write(to: copy)
        for source in [root.appending(path: "Movie.mp4.srt"), copy] {
            let destination = try SubtitleMatcher.importDestination(
                for: source, video: root.appending(path: "Movie.mkv"))
            #expect(destination.lastPathComponent == "Movie.mkv.srt")
        }
        #expect(
            try SubtitleMatcher.importDestination(for: copy, video: root.appending(path: "Movie.mp4"))
                .lastPathComponent == "Movie.mp4.srt")

        // 带语言的优先于不带的；内容不同的都留着。
        try write("tagged", to: "Movie.srt", "Movie.zh.srt")
        try write("other", to: "Movie.en.srt")
        #expect(try listed(for: "Movie.mkv") == ["Movie.en.srt", "Movie.mkv.srt", "Movie.zh.srt"])

        // 自己名下不带语言的那份留下，沿用被隐藏那份的语言 tag。
        try write("inherit", to: "Movie.mkv.2.srt", "Movie.mp4.chs.srt")
        let kept = try SubtitleMatcher.matches(for: root.appending(path: "Movie.mkv"))
        #expect(
            kept.map(\.url.lastPathComponent) == ["Movie.en.srt", "Movie.mkv.2.srt", "Movie.mkv.srt", "Movie.zh.srt"])
        #expect(kept.map(\.tag) == ["en", "chs", nil, "zh"])
    }

    @Test func importDestinationFallsBackWhenALongerVideoOwnsTheFullName() throws {
        let fileManager = FileManager.default
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }
        let video = root.appending(path: "Movie.mkv")
        let picked = root.appending(path: "picked.srt")
        for name in ["Movie.mkv", "Movie.mp4", "Movie.mkv.mp4"] { try Data().write(to: root.appending(path: name)) }
        try Data("picked".utf8).write(to: picked)

        let destination = try SubtitleMatcher.importDestination(for: picked, video: video)

        #expect(destination.lastPathComponent == "Movie.srt")
        try fileManager.copyItem(at: picked, to: destination)
        #expect(try SubtitleMatcher.matches(for: video).map(\.url.lastPathComponent) == ["Movie.srt"])
    }

    @Test func videoExtensionOfAMissingVideoIsNotATag() {
        let candidates = [
            file("Movie.mp4"), file("Movie.avi"),
            file("Movie.mkv.srt"), file("Movie.mkv.2.srt"), file("Movie.mkv.zh.srt"),
        ]

        for video in ["Movie.mp4", "Movie.avi"] {
            let matches = SubtitleMatcher.matches(for: file(video), among: candidates)
            #expect(matches.map(\.url.lastPathComponent) == ["Movie.mkv.2.srt", "Movie.mkv.srt", "Movie.mkv.zh.srt"])
            #expect(matches.map(\.tag) == ["2", nil, "zh"])
        }
    }

    @Test func videosWhoseExtensionsDifferOnlyInCaseShareTheSubtitle() {
        let candidates = [file("Movie.mkv"), file("Movie.MKV"), file("Movie.mkv.srt")]

        for video in ["Movie.mkv", "Movie.MKV"] {
            let matches = SubtitleMatcher.matches(for: file(video), among: candidates)
            #expect(matches.map(\.url.lastPathComponent) == ["Movie.mkv.srt"])
        }
    }

    @Test func rejectsEmptyTag() {
        let matches = SubtitleMatcher.matches(for: file("Movie.mkv"), among: [file("Movie..srt")])

        #expect(matches.isEmpty)
    }
}
