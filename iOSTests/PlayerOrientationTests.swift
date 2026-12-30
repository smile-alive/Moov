import Testing
import UIKit

@testable import Moov

struct PlayerOrientationTests {
    @Test func deviceLandscapeIsMirroredInTheInterface() {
        #expect(PlayerOrientation.mask(forDevice: .landscapeLeft) == .landscapeRight)
        #expect(PlayerOrientation.mask(forDevice: .landscapeRight) == .landscapeLeft)
        #expect(PlayerOrientation.mask(forDevice: .portrait) == .portrait)
    }

    @Test func unclearDeviceOrientationsLeaveTheInterfaceAlone() {
        for orientation: UIDeviceOrientation in [.faceUp, .faceDown, .unknown, .portraitUpsideDown] {
            #expect(PlayerOrientation.mask(forDevice: orientation) == nil)
        }
    }

    @Test func lockKeepsTheCurrentInterfaceOrientation() {
        #expect(PlayerOrientation.mask(forInterface: .landscapeLeft) == .landscapeLeft)
        #expect(PlayerOrientation.mask(forInterface: .landscapeRight) == .landscapeRight)
        #expect(PlayerOrientation.mask(forInterface: .portrait) == .portrait)
        #expect(PlayerOrientation.mask(forInterface: .unknown) == .allButUpsideDown)
    }

    @Test func rotateButtonHoldsUntilTheDeviceMatches() {
        let landscape = OrientationHold.rotating(toLandscape: true)
        #expect(landscape.target == .landscape)
        #expect(!landscape.releases(.portrait))
        #expect(landscape.releases(.landscapeLeft))
        #expect(landscape.releases(.landscapeRight))

        let portrait = OrientationHold.rotating(toLandscape: false)
        #expect(portrait.target == .portrait)
        #expect(!portrait.releases(.landscapeLeft))
        #expect(portrait.releases(.portrait))
    }

    @Test func returningHoldsUntilTheDeviceTurns() throws {
        let hold = try #require(OrientationHold.restoring(.landscapeRight, device: .portrait))
        #expect(hold.target == .landscapeRight)
        #expect(!hold.releases(.portrait))
        #expect(hold.releases(.landscapeLeft))

        let flat = try #require(OrientationHold.restoring(.landscapeRight, device: nil))
        #expect(flat.releases(.portrait))
    }

    @Test func returningNeedsNoHoldWhenTheDeviceAlreadyMatches() {
        #expect(OrientationHold.restoring(.landscapeRight, device: .landscapeRight) == nil)
        #expect(OrientationHold.restoring(.unknown, device: .portrait) == nil)
    }

    /// SwiftUI 不再转发场景代理时编译不报错，只是转屏按钮和锁定都失效。
    @Test(.enabled { await UIDevice.current.userInterfaceIdiom == .phone }, .timeLimit(.minutes(1)))
    func systemAppliesTheSupportedOrientations() async throws {
        defer { PlayerOrientation.followDevice() }

        PlayerOrientation.rotate(toLandscape: true)
        while PlayerOrientation.interfaceOrientation?.isLandscape != true {
            try await Task.sleep(for: .milliseconds(100))
        }
        let landscape = try #require(PlayerOrientation.interfaceOrientation)

        PlayerOrientation.lockToCurrent()
        #expect(PlayerOrientation.supportedOrientations == PlayerOrientation.mask(forInterface: landscape))
        PlayerOrientation.unlock()
        #expect(PlayerOrientation.supportedOrientations == .landscape)
        PlayerOrientation.followDevice()
        #expect(PlayerOrientation.supportedOrientations == .allButUpsideDown)
    }
}
