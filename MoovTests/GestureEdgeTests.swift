import Testing

@testable import Moov

struct GestureEdgeTests {
    private func reports(start: Double, _ frames: [Double], max upper: Double = 1) -> [Bool] {
        var edge = GestureEdge(start: start, max: upper, rearmDistance: 0.02)
        return frames.map { edge.reached($0, max: upper) }
    }

    @Test func reportsArrivingAtEitherEndOnce() {
        #expect(reports(start: 0.4, [0.7, 1, 1, 1]) == [false, true, false, false])
        #expect(reports(start: 0.4, [0.1, 0, 0]) == [false, true, false])
    }

    @Test func startingAtAnEndAndPushingFurtherIsSilent() {
        #expect(reports(start: 1, [1, 1]) == [false, false])
        #expect(reports(start: 0, [0]) == [false])
        // 播放结束时，引擎时钟可能略小于视频时长。
        #expect(reports(start: 0.995, [1]) == [false])
    }

    @Test func jitterAtTheEndDoesNotRepeat() {
        #expect(reports(start: 0.5, [1, 0.998, 1, 0.99, 1]) == [true, false, false, false, false])
    }

    @Test func comingBackAfterLeavingReportsAgain() {
        #expect(reports(start: 0.5, [1, 0.9, 1]) == [true, false, true])
        #expect(reports(start: 1, [0.5, 0]) == [false, true])
    }

    @Test func emptyRangeNeverReports() {
        var edge = GestureEdge(start: 0, max: 0, rearmDistance: 0)
        #expect([0, 0].map { edge.reached($0, max: 0) } == [false, false])
    }

    @Test func upperBoundCanChangeDuringTheGesture() {
        var edge = GestureEdge(start: 300, max: 600, rearmDistance: 3.6)
        let frames: [(value: Double, max: Double)] = [(590, 600), (600, 600), (600, 700), (700, 700)]
        #expect(frames.map { edge.reached($0.value, max: $0.max) } == [false, true, false, true])
    }
}
