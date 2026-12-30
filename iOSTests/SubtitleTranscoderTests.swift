import Foundation
import Testing

@testable import Moov

// `@Test` 的参数在主 actor 之外求值，用到的数据不能隔离。
nonisolated struct SubtitleTranscoderTests {
    private static func encoding(_ cf: CFStringEncodings) -> String.Encoding {
        String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(cf.rawValue)))
    }

    private static func srt(_ lines: [String]) -> String {
        lines.enumerated()
            .map { "\($0 + 1)\n00:00:0\($0),000 --> 00:00:0\($0 + 1),000\n\($1)\n" }
            .joined(separator: "\n")
    }

    private static let simplified = srt(["你好，这是一条简体中文字幕。", "我们明天早上八点在车站见面，不要迟到。", "这部电影讲的是一个关于时间的故事。"])
    private static let traditional = srt(["你好，這是一條繁體中文字幕。", "我們明天早上八點在車站見面，不要遲到。", "這部電影講的是一個關於時間的故事。"])
    private static let bilingual = srt([
        "你好，这是字幕。\nHello, this is a subtitle line in English.", "我们走吧。\nLet's get out of here before they come back.",
    ])
    private static let japanese = srt(["こんにちは、これは日本語の字幕です。", "明日の朝八時に駅で会いましょう。"])
    private static let korean = srt(["안녕하세요, 이것은 한국어 자막입니다.", "내일 아침 여덟 시에 역에서 만나요."])
    /// 真实 ASS 文件的头部常比对白长，ASCII 字符占多数。
    private static let ass = """
        [Script Info]
        ScriptType: v4.00+
        PlayResX: 1920
        PlayResY: 1080

        [V4+ Styles]
        Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
        Style: Default,Arial,48,&H00FFFFFF,&H000000FF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,2,2,2,10,10,10,1

        [Events]
        Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
        Dialogue: 0,0:00:01.00,0:00:03.00,Default,,0,0,0,,你好，这是字幕。
        Dialogue: 0,0:00:04.00,0:00:06.00,Default,,0,0,0,,{\\fs32}我们走吧。\\NLet's get out of here.
        """

    @Test(arguments: [
        (simplified, encoding(.GB_18030_2000)),
        (traditional, encoding(.big5)),
        (bilingual, encoding(.GB_18030_2000)),
        (ass, encoding(.GB_18030_2000)),
        (japanese, .shiftJIS),
        (korean, encoding(.EUC_KR)),
    ])
    func readsCJKEncodings(text: String, encoding: String.Encoding) throws {
        let data = try #require(text.data(using: encoding))

        #expect(SubtitleTranscoder.utf8Text(from: data) == text)
    }

    /// 引擎能直接读取这些编码，误转码会破坏原文。
    @Test(arguments: [
        (simplified, String.Encoding.utf8),
        (simplified, .utf16),
        (
            srt([
                "Il a été très étonné de la réalité.", "Où êtes-vous allés cet été, à Paris ?",
                "Ça ne me dérange pas du tout.",
            ]), .windowsCP1252
        ),
        (
            srt([
                "Schöne Grüße aus München, wir müssen später darüber reden.",
                "Das Mädchen hört für längere Zeit Musik.",
            ]), .windowsCP1252
        ),
        (
            srt([
                "I was sitting in the café when she walked in, and nobody said a word.",
                "It was all rather naïve of him, wasn't it?",
            ]), .windowsCP1252
        ),
        (srt(["Bugün hava çok güzel, dışarı çıkalım mı?", "Şimdi gitmeliyiz, yoksa geç kalacağız."]), .windowsCP1254),
        (srt(["Привет, это русские субтитры.", "Мы встретимся завтра утром на вокзале."]), .windowsCP1251),
    ])
    func leavesOtherEncodingsAlone(text: String, encoding: String.Encoding) throws {
        let data = try #require(text.data(using: encoding))

        #expect(SubtitleTranscoder.utf8Text(from: data) == nil)
    }

    @Test(arguments: [
        (simplified, encoding(.GB_18030_2000), Data(), Data([0x81])),
        (simplified, encoding(.GB_18030_2000), Data(), Data([0xFF])),
        (traditional, encoding(.big5), Data(), Data([0xA4])),
        (simplified, encoding(.GB_18030_2000), Data([0xEF, 0xBB, 0xBF]), Data()),
    ])
    func readsCJKTextAroundOneInvalidByte(text: String, encoding: String.Encoding, prefix: Data, suffix: Data) throws {
        let data = prefix + (try #require(text.data(using: encoding))) + suffix
        let cue = try #require(text.split(separator: "\n").last)

        #expect(SubtitleTranscoder.utf8Text(from: data)?.contains(cue) == true)
    }

    /// 0x81 在 Windows-1252 中没有对应字符。
    @Test func leavesDamagedWesternTextAlone() throws {
        let text = Self.srt([
            "Il a été très étonné de la réalité.", "Où êtes-vous allés cet été, à Paris ?",
            "Ça ne me dérange pas du tout.",
        ])
        let data = try #require(text.data(using: .windowsCP1252)) + Data([0x81])

        #expect(SubtitleTranscoder.utf8Text(from: data) == nil)
    }

    @Test func leavesDamagedUnicodeTextAlone() throws {
        for cues in [1, 3, 10, 20, 50] {
            let text = Self.srt(Array(repeating: "你好，这是一条简体中文字幕。", count: cues))
            #expect(SubtitleTranscoder.utf8Text(from: Data(text.utf8).dropLast(2)) == nil)
            #expect(SubtitleTranscoder.utf8Text(from: Data(text.utf8).dropLast(1)) == nil)
            let utf16 = try #require(text.data(using: .utf16LittleEndian)) + Data([0x0A])
            #expect(SubtitleTranscoder.utf8Text(from: utf16) == nil)
        }
    }

    @Test func playableURLIsAUTF8CopyUnderTheSameName() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let gbk = directory.appending(path: "Movie.chs.srt")
        let original = try #require(Self.simplified.data(using: Self.encoding(.GB_18030_2000)))
        try original.write(to: gbk)
        let utf8 = directory.appending(path: "Movie.zh.srt")
        try Data(Self.simplified.utf8).write(to: utf8)
        let bitmap = directory.appending(path: "Movie.sup")
        try original.write(to: bitmap)

        let copy = SubtitleTranscoder.playableURL(for: gbk)
        // 转码副本在共享目录中，清理测试目录时不会删除它。
        defer { try? FileManager.default.removeItem(at: copy) }
        let missing = directory.appending(path: "Missing.srt")

        #expect(copy != gbk)
        #expect(copy.lastPathComponent == "Movie.chs.srt")
        #expect(try String(contentsOf: copy, encoding: .utf8) == Self.simplified)
        #expect(try Data(contentsOf: gbk) == original)
        #expect(SubtitleTranscoder.playableURL(for: utf8) == utf8)
        #expect(SubtitleTranscoder.playableURL(for: bitmap) == bitmap)
        #expect(SubtitleTranscoder.playableURL(for: missing) == missing)
    }
}
