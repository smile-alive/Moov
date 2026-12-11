import Testing

@testable import Moov

struct PinchSnapTests {
    /// 从 `start` 模式起手、逐帧经过 `frames`，对应每帧有没有报告吸附。
    private func reports(from start: PlayerModel.PictureMode, _ frames: [PlayerModel.PictureMode]) -> [Bool] {
        var snap = PinchSnap(startingIn: start)
        return frames.map { snap.entered($0) }
    }

    @Test func stayingInTheStartingModeIsNotASnap() {
        #expect(reports(from: .fit, [.fit, .fit]) == [false, false])
        #expect(reports(from: .fill, [.fill]) == [false])
    }

    @Test func firstFrameAlreadyInsideTheSnapRangeReports() {
        // 起手前是自定义比例，手势开始时两指已经捏进了吸附范围。
        #expect(reports(from: .custom, [.fit, .fit]) == [true, false])
    }

    @Test func enteringFitOrFillReportsOnce() {
        #expect(reports(from: .fit, [.custom, .fill, .fill]) == [false, true, false])
    }

    @Test func jumpingStraightBetweenFitAndFillReports() {
        #expect(reports(from: .fit, [.fill, .fit]) == [true, true])
    }

    @Test func hoveringAtTheSnapBoundaryDoesNotRepeat() {
        #expect(reports(from: .custom, [.fit, .custom, .fit, .custom, .fit]) == [true, false, false, false, false])
    }

    @Test func leavingToCustomIsNeverReported() {
        #expect(reports(from: .fill, [.custom]) == [false])
    }
}
