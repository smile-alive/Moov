import Testing

@testable import Moov

struct ResumePolicyTests {
    @Test func resumesFromSavedPosition() {
        #expect(ResumePolicy.startPosition(saved: 600, duration: 3600) == 600)
    }

    @Test func startsOverWhenUnderFiveSeconds() {
        #expect(ResumePolicy.startPosition(saved: 4.9, duration: 3600) == 0)
        #expect(ResumePolicy.startPosition(saved: 5, duration: 3600) == 5)
    }

    @Test func startsOverWhenLessThanThirtySecondsRemain() {
        #expect(ResumePolicy.startPosition(saved: 3571, duration: 3600) == 0)
        #expect(ResumePolicy.startPosition(saved: 3570, duration: 3600) == 3570)
        #expect(ResumePolicy.startPosition(saved: 3600, duration: 3600) == 0)
    }

    @Test func startsOverWithoutKnownDuration() {
        #expect(ResumePolicy.startPosition(saved: 600, duration: 0) == 0)
        #expect(ResumePolicy.startPosition(saved: .nan, duration: 3600) == 0)
    }
}
