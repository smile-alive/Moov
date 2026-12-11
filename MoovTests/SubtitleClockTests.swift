import Foundation
import Testing

@testable import Moov

struct SubtitleClockTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000)

    @Test func holdsLastTickWhileNotRunning() {
        var clock = SubtitleClock()
        clock.tick(10, at: t0)
        #expect(clock.sourceTime(at: t0.addingTimeInterval(5)) == 10)
    }

    @Test func interpolatesBetweenTicksWhileRunning() {
        var clock = SubtitleClock()
        clock.tick(10, at: t0)
        clock.setRunning(true, at: t0)
        #expect(abs(clock.sourceTime(at: t0.addingTimeInterval(0.2)) - 10.2) < 1e-9)
        clock.tick(10.25, at: t0.addingTimeInterval(0.25))
        #expect(abs(clock.sourceTime(at: t0.addingTimeInterval(0.35)) - 10.35) < 1e-9)
    }

    @Test func extrapolationIsCapped() {
        var clock = SubtitleClock()
        clock.tick(10, at: t0)
        clock.setRunning(true, at: t0)
        #expect(abs(clock.sourceTime(at: t0.addingTimeInterval(30)) - (10 + SubtitleClock.maxExtrapolation)) < 1e-9)
    }

    @Test func pausingFreezesAndResumingContinuesFromThere() {
        var clock = SubtitleClock()
        clock.tick(10, at: t0)
        clock.setRunning(true, at: t0)
        clock.setRunning(false, at: t0.addingTimeInterval(0.2))
        #expect(abs(clock.sourceTime(at: t0.addingTimeInterval(60)) - 10.2) < 1e-9)
        clock.setRunning(true, at: t0.addingTimeInterval(60))
        #expect(abs(clock.sourceTime(at: t0.addingTimeInterval(60.1)) - 10.3) < 1e-9)
    }

    @Test func dateBeforeTheAnchorDoesNotRewind() {
        var clock = SubtitleClock()
        clock.tick(10, at: t0)
        clock.setRunning(true, at: t0)
        #expect(clock.sourceTime(at: t0.addingTimeInterval(-1)) == 10)
    }
}

struct SubtitleOffsetTests {
    @Test func stepsAreTenthsWithoutFloatDrift() {
        var offset = 0.0
        for _ in 0..<30 { offset = SubtitleOffset.clamped(offset + 0.1) }
        #expect(offset == 3.0)
        offset = SubtitleOffset.clamped(offset - 0.1)
        #expect(offset == 2.9)
    }

    @Test func clampsToThirtySeconds() {
        #expect(SubtitleOffset.clamped(34.95) == 30)
        #expect(SubtitleOffset.clamped(-34.9) == -30)
        #expect(SubtitleOffset.clamped(.nan) == 0)
        #expect(SubtitleOffset.clamped(100) == 30)
    }

    @Test func positiveOffsetShowsCuesLater() {
        // Cue 10...12 加 +2 s 偏移后，在源时间 12...14 显示。
        #expect(!SubtitleOffset.isActive(start: 10, end: 12, sourceTime: 11, offset: 2))
        #expect(SubtitleOffset.isActive(start: 10, end: 12, sourceTime: 12, offset: 2))
        #expect(SubtitleOffset.isActive(start: 10, end: 12, sourceTime: 13.9, offset: 2))
        #expect(!SubtitleOffset.isActive(start: 10, end: 12, sourceTime: 14, offset: 2))
    }

    @Test func endIsExclusiveAndStartInclusive() {
        #expect(SubtitleOffset.isActive(start: 10, end: 12, sourceTime: 10, offset: 0))
        #expect(!SubtitleOffset.isActive(start: 10, end: 12, sourceTime: 12, offset: 0))
    }

    @Test func negativeOffsetShowsCuesEarlier() {
        #expect(SubtitleOffset.isActive(start: 10, end: 12, sourceTime: 8.5, offset: -2))
    }
}
