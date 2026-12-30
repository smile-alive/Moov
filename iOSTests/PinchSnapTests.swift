import Testing

@testable import Moov

struct PinchSnapTests {
    private func reports(from start: PlayerModel.PictureMode, _ frames: [PlayerModel.PictureMode]) -> [Bool] {
        var snap = PinchSnap(startingIn: start)
        return frames.map { snap.entered($0) }
    }

    @Test func stayingInTheStartingModeIsNotASnap() {
        #expect(reports(from: .fit, [.fit, .fit]) == [false, false])
        #expect(reports(from: .fill, [.fill]) == [false])
    }

    @Test func firstFrameAlreadyInsideTheSnapRangeReports() {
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
