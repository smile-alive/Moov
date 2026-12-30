import Foundation
import Testing

@testable import Moov

struct LibraryRouteTests {
    private let folder = LibraryRoute.folder(URL(filePath: "/Documents/Shows"))
    private let video = LibraryRoute.video(VideoFile(url: URL(filePath: "/Documents/a.mkv")))

    @Test func keepsPathsWithAtMostOnePlayerAtTheEnd() {
        #expect(LibraryRoute.endingAtPlayer([]) == [])
        #expect(LibraryRoute.endingAtPlayer([folder, .settings]) == [folder, .settings])
        #expect(LibraryRoute.endingAtPlayer([folder, video]) == [folder, video])
    }

    @Test func dropsEverythingPushedAfterThePlayer() {
        #expect(LibraryRoute.endingAtPlayer([folder, video, video]) == [folder, video])
        #expect(LibraryRoute.endingAtPlayer([video, .settings]) == [video])
    }
}
