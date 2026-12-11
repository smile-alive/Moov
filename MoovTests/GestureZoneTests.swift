import CoreGraphics
import Testing

@testable import Moov

struct GestureZoneTests {
    @Test func thirdsOfWidth() {
        #expect(GestureZone.third(of: 0, width: 300) == .left)
        #expect(GestureZone.third(of: 99, width: 300) == .left)
        #expect(GestureZone.third(of: 100, width: 300) == .middle)
        #expect(GestureZone.third(of: 199, width: 300) == .middle)
        #expect(GestureZone.third(of: 200, width: 300) == .right)
        #expect(GestureZone.third(of: 300, width: 300) == .right)
    }

    @Test func zeroWidthIsMiddle() {
        #expect(GestureZone.third(of: 10, width: 0) == .middle)
    }

    @Test func halvesOfWidth() {
        #expect(GestureZone.half(of: 149, width: 300) == .left)
        #expect(GestureZone.half(of: 150, width: 300) == .right)
    }

    @Test func edgeBandIsTwentyFourPointsOnEverySide() {
        let size = CGSize(width: 800, height: 400)
        #expect(GestureZone.isInEdgeBand(CGPoint(x: 23, y: 200), in: size))
        #expect(GestureZone.isInEdgeBand(CGPoint(x: 400, y: 23), in: size))
        #expect(GestureZone.isInEdgeBand(CGPoint(x: 777, y: 200), in: size))
        #expect(GestureZone.isInEdgeBand(CGPoint(x: 400, y: 377), in: size))
        #expect(!GestureZone.isInEdgeBand(CGPoint(x: 24, y: 24), in: size))
        #expect(!GestureZone.isInEdgeBand(CGPoint(x: 776, y: 376), in: size))
    }
}
