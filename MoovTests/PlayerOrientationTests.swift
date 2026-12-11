import Testing
import UIKit

@testable import Moov

struct PlayerOrientationTests {
    /// 设备向左横放时界面是 landscapeRight，反过来也一样。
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
}
