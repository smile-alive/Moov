import Foundation
import Testing

@testable import Moov

struct HUDFormatTests {
    private let english = Locale(identifier: "en")
    private let chinese = Locale(identifier: "zh-Hans")

    @Test func skipTextUsesSignedSeconds() {
        #expect(HUDFormat.skipText(.forward, totalSeconds: 20, locale: english) == "+20 s")
        #expect(HUDFormat.skipText(.backward, totalSeconds: 20, locale: english) == "\u{2212}20 s")
        #expect(HUDFormat.skipText(.forward, totalSeconds: 20, locale: chinese) == "+20 秒")
        #expect(HUDFormat.skipText(.backward, totalSeconds: 20, locale: chinese) == "\u{2212}20 秒")
    }

    @Test func seekDetailShowsOffsetAndTotal() {
        #expect(HUDFormat.seekDetail(delta: 438, duration: 9972, locale: english) == "+7:18 · 2:46:12 total")
        #expect(HUDFormat.seekDetail(delta: 438, duration: 9972, locale: chinese) == "+7:18 · 共 2:46:12")
        #expect(HUDFormat.seekDetail(delta: -5, duration: 100, locale: chinese) == "\u{2212}0:05 · 共 1:40")
        #expect(HUDFormat.seekDetail(delta: 3, duration: 0, locale: english) == "+0:03")
    }

    @Test func spokenPositionNamesTheUnits() {
        #expect(
            HUDFormat.spokenPosition(current: 754, duration: 5025, locale: english)
                == "12 minutes, 34 seconds of 1 hour, 23 minutes, 45 seconds")
        #expect(HUDFormat.spokenPosition(current: 754, duration: 5025, locale: chinese) == "12分钟34秒钟，共 1小时23分钟45秒钟")
        #expect(HUDFormat.spokenPosition(current: 3, duration: 0, locale: english) == "3 seconds")
        #expect(HUDFormat.spokenPosition(current: .nan, duration: 0, locale: english) == "0 seconds")
    }

    @Test func zoomScaleHasOneDecimal() {
        #expect(HUDFormat.zoomScale(1.76, locale: english) == "1.8×")
        #expect(HUDFormat.zoomScale(3, locale: english) == "3.0×")
    }

    @Test func volumeSymbolAndPercent() {
        #expect(HUDFormat.volumeSymbol(0) == "speaker.slash.fill")
        #expect(HUDFormat.volumeSymbol(0.4) == "speaker.wave.3.fill")
        #expect(HUDFormat.percent(0.456) == 46)
        #expect(HUDFormat.percent(2) == 100)
    }
}
