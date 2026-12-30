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
        let staging = root.appending(path: "staging", directoryHint: .isDirectory)
        let video = library.appending(path: "Movie.mkv")
        try Data().write(to: video)
        let picked = downloads.appending(path: "whatever.srt")
        try Data("picked".utf8).write(to: picked)

        let first = try SubtitleModel.placeImport(picked, besideVideo: video, staging: staging)

        #expect(try fileManager.contentsOfDirectory(atPath: staging.path(percentEncoded: false)).isEmpty)
        #expect(first.lastPathComponent == "Movie.srt")
        #expect(try Data(contentsOf: first) == Data("picked".utf8))
        #expect(fileManager.fileExists(atPath: picked.path(percentEncoded: false)))

        let again = try SubtitleModel.placeImport(picked, besideVideo: video, staging: staging)
        #expect(again.lastPathComponent == "Movie.srt")
        #expect(throws: (any Error).self) {
            try SubtitleModel.placeImport(
                downloads.appending(path: "missing.srt"), besideVideo: video, staging: staging)
        }
        #expect(try fileManager.contentsOfDirectory(atPath: staging.path(percentEncoded: false)).isEmpty)
        #expect(
            try fileManager.contentsOfDirectory(atPath: library.path(percentEncoded: false)).sorted() == [
                "Movie.mkv", "Movie.srt",
            ])
    }
}
