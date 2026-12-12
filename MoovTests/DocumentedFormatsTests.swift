import Foundation
import Testing

@testable import Moov

/// PRD 和两份 README 都抄了一份字幕扩展名列表，以 `SubtitleMatcher.extensions` 为准。
struct DocumentedFormatsTests {
    private static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    @Test(arguments: ["README.md", "README.zh-CN.md", "docs/PRD.md"])
    func subtitleExtensionsMatchCode(_ path: String) throws {
        let text = try String(contentsOf: Self.root.appending(path: path), encoding: .utf8)
        let line = try #require(text.split(separator: "\n").first { $0.contains("`.srt`") }, "\(path)")
        let listed = line.matches(of: /`\.([a-z0-9]+)`/).map { String($0.1) }
        #expect(Set(listed) == SubtitleMatcher.extensions, "\(path)")
    }
}
