import Testing

@testable import Moov

struct TimeFormatTests {
    @Test func formatsMinutesAndSeconds() {
        #expect(TimeFormat.clock(0) == "0:00")
        #expect(TimeFormat.clock(5) == "0:05")
        #expect(TimeFormat.clock(65) == "1:05")
        #expect(TimeFormat.clock(3599) == "59:59")
    }

    @Test func formatsHours() {
        #expect(TimeFormat.clock(3600) == "1:00:00")
        #expect(TimeFormat.clock(9972) == "2:46:12")
    }

    @Test func dropsFractionsInsteadOfRounding() {
        #expect(TimeFormat.clock(59.9) == "0:59")
        #expect(TimeFormat.clock(3599.99) == "59:59")
    }

    @Test func treatsInvalidAsZero() {
        #expect(TimeFormat.clock(-3) == "0:00")
        #expect(TimeFormat.clock(.nan) == "0:00")
        #expect(TimeFormat.clock(.infinity) == "0:00")
    }

    @Test func remainingIsNegative() {
        #expect(TimeFormat.remaining(current: 60, duration: 143) == "\u{2212}1:23")
        #expect(TimeFormat.remaining(current: 200, duration: 143) == "\u{2212}0:00")
    }

    @Test func signedOffsets() {
        #expect(TimeFormat.signedOffset(438) == "+7:18")
        #expect(TimeFormat.signedOffset(-5) == "\u{2212}0:05")
        #expect(TimeFormat.signedOffset(0) == "+0:00")
        #expect(TimeFormat.signedOffset(-0.4) == "+0:00")
    }
}
