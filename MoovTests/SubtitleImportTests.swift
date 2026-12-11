import Foundation
import Testing

@testable import Moov

@MainActor
struct SubtitleImportTests {
    @Test func importCopiesBesideTheVideoOnceAndReusesTheCopy() throws {
        let fileManager = FileManager.default
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let library = root.appending(path: "library", directoryHint: .isDirectory)
        let downloads = root.appending(path: "downloads", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: library, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }
        let video = library.appending(path: "Movie.mkv")
        try Data().write(to: video)
        let picked = downloads.appending(path: "whatever.srt")
        try Data("picked".utf8).write(to: picked)

        let first = try SubtitleModel.placeImport(picked, besideVideo: video)

        #expect(first.lastPathComponent == "Movie.srt")
        #expect(try Data(contentsOf: first) == Data("picked".utf8))
        #expect(fileManager.fileExists(atPath: picked.path(percentEncoded: false)))

        // 再导入同一份字幕时，复用已有副本，不因目标已存在而报错。
        #expect(try SubtitleModel.placeImport(picked, besideVideo: video).lastPathComponent == "Movie.srt")
        #expect(
            try fileManager.contentsOfDirectory(atPath: library.path(percentEncoded: false)).sorted() == [
                "Movie.mkv", "Movie.srt",
            ])
    }
}
