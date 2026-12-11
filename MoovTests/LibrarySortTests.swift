import Foundation
import Testing

@testable import Moov

struct LibrarySortTests {
    private func video(_ name: String, added: TimeInterval = 0) -> LibraryVideo {
        LibraryVideo(
            file: VideoFile(url: URL(filePath: "/Documents/\(name)")), relativePath: name,
            added: Date(timeIntervalSince1970: added), cacheKey: name)
    }

    private func names(_ videos: [LibraryVideo]) -> [String] { videos.map(\.relativePath) }

    @Test func sortsByNameNaturally() {
        let videos = [video("b.mkv"), video("Episode 10.mkv"), video("a.mkv"), video("Episode 2.mkv")]
        #expect(names(LibrarySort.name.sorted(videos)) == ["a.mkv", "b.mkv", "Episode 2.mkv", "Episode 10.mkv"])
    }

    @Test func sortsNewestAddedFirstThenByName() {
        let videos = [video("old.mkv", added: 1), video("b.mkv", added: 5), video("a.mkv", added: 5)]
        #expect(names(LibrarySort.dateAdded.sorted(videos)) == ["a.mkv", "b.mkv", "old.mkv"])
    }

    @Test func sortsRecentlyPlayedFirstAndUnplayedLastByName() {
        let videos = [video("unplayed b.mkv"), video("older.mkv"), video("unplayed a.mkv"), video("newer.mkv")]
        let lastPlayed = [
            "older.mkv": Date(timeIntervalSince1970: 10),
            "newer.mkv": Date(timeIntervalSince1970: 20),
        ]
        #expect(
            names(LibrarySort.recentlyPlayed.sorted(videos, lastPlayed: lastPlayed))
                == ["newer.mkv", "older.mkv", "unplayed a.mkv", "unplayed b.mkv"])
    }

    @Test func storesAsStableRawValues() {
        #expect(LibrarySort.allCases.map(\.rawValue) == ["name", "dateAdded", "recentlyPlayed"])
    }
}
