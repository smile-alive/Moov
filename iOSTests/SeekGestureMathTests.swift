import CoreGraphics
import Testing

@testable import Moov

struct SeekGestureMathTests {
    @Test func fullWidthCoversThreeMinutesOnALongVideo() {
        let target = SeekGestureMath.target(start: 1000, translation: 400, width: 400, duration: 7200)
        #expect(abs(target - 1180) < 0.0001)
        let half = SeekGestureMath.target(start: 1000, translation: -200, width: 400, duration: 7200)
        #expect(abs(half - 910) < 0.0001)
    }

    @Test func fullWidthCoversTheWholeShortVideo() {
        let target = SeekGestureMath.target(start: 10, translation: 200, width: 400, duration: 60)
        #expect(abs(target - 40) < 0.0001)
    }

    @Test func clampsToTheVideo() {
        #expect(SeekGestureMath.target(start: 10, translation: -400, width: 400, duration: 600) == 0)
        #expect(SeekGestureMath.target(start: 590, translation: 400, width: 400, duration: 600) == 600)
    }

    @Test func unknownDurationOrWidthKeepsTheStart() {
        #expect(SeekGestureMath.target(start: 5, translation: 100, width: 400, duration: 0) == 5)
        #expect(SeekGestureMath.target(start: 5, translation: 100, width: 0, duration: 600) == 5)
    }
}
