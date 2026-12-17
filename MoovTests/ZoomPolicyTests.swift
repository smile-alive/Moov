import CoreGraphics
import Testing

@testable import Moov

struct ZoomPolicyTests {
    private let landscape = CGSize(width: 852, height: 393)
    private let portrait = CGSize(width: 393, height: 852)

    @Test func fillScaleCoversContainer() {
        let wide = ZoomPolicy.fillScale(videoAspect: 16.0 / 9.0, container: landscape)
        #expect(abs(wide - (852.0 / 393.0) / (16.0 / 9.0)) < 0.0001)

        let scope = ZoomPolicy.fillScale(videoAspect: 2.39, container: portrait)
        #expect(abs(scope - 2.39 / (393.0 / 852.0)) < 0.0001)
    }

    @Test func fillScaleIsOneWhenUnknown() {
        #expect(ZoomPolicy.fillScale(videoAspect: nil, container: landscape) == 1)
        #expect(ZoomPolicy.fillScale(videoAspect: 1.78, container: .zero) == 1)
        #expect(ZoomPolicy.fillScale(videoAspect: 0, container: landscape) == 1)
    }

    @Test func snapsToFitAndFill() {
        #expect(ZoomPolicy.snapped(1.08, fillScale: 1.5) == 1)
        #expect(ZoomPolicy.snapped(1.42, fillScale: 1.5) == 1.5)
        #expect(ZoomPolicy.snapped(2.5, fillScale: 1.5) == 2.5)
    }

    @Test func clampsToRange() {
        #expect(ZoomPolicy.snapped(0.7, fillScale: 1.5) == 0.7)
        #expect(ZoomPolicy.snapped(0.3, fillScale: 1.5) == 0.5)
        #expect(ZoomPolicy.snapped(9, fillScale: 1.5) == 5)
        #expect(ZoomPolicy.clamped(0.2, fillScale: 1.5) == 0.5)
    }

    @Test func upperClampNeverCutsBelowFill() {
        #expect(ZoomPolicy.clamped(7, fillScale: 6) == 6)
        #expect(ZoomPolicy.snapped(6, fillScale: 6) == 6)
    }
}
