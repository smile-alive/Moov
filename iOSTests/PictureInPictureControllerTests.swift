import AetherEngine
import Foundation
import Testing

@testable import Moov

@MainActor
struct PictureInPictureControllerTests {
    @Test(arguments: [false, true])
    func backgroundPlaybackIsOnWhileTheWindowIsOpen(backgroundAudio: Bool) throws {
        let suite = "PictureInPictureControllerTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(backgroundAudio, forKey: PlayerSettings.Key.backgroundAudio)
        let engine = try AetherEngine()
        engine.backgroundPlaybackEnabled = backgroundAudio
        let controller = PictureInPictureController(engine: engine, defaults: defaults)

        controller.windowStateChanged(isActive: true)
        #expect(engine.backgroundPlaybackEnabled)
        #expect(engine.pictureInPictureActive)

        controller.windowStateChanged(isActive: false)
        #expect(engine.backgroundPlaybackEnabled == backgroundAudio)
        #expect(!engine.pictureInPictureActive)
    }
}
