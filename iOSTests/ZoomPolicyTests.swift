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

    @Test func pinchCenterKeepsContentUnderFingers() {
        let anchor = CGPoint(x: 100, y: -40)
        let offset = ZoomPolicy.anchoredOffset(from: .zero, startAnchor: anchor, anchor: anchor, ratio: 2)
        #expect(offset == CGSize(width: -100, height: 40))

        let moved = ZoomPolicy.anchoredOffset(
            from: offset, startAnchor: anchor, anchor: CGPoint(x: 120, y: -40), ratio: 1)
        #expect(moved == CGSize(width: -80, height: 40))
    }

    @Test func offsetStaysInsidePicture() {
        // 16:9 画面在横屏容器里宽 698.67、高 393，放大 2 倍后两个方向都超出。
        let clamped = ZoomPolicy.clampedOffset(
            CGSize(width: 900, height: -900), scale: 2, videoAspect: 16.0 / 9.0, container: landscape)
        #expect(abs(clamped.width - (393 * 16.0 / 9.0 * 2 - 852) / 2) < 0.0001)
        #expect(abs(clamped.height + 393.0 / 2) < 0.0001)

        let fitted = ZoomPolicy.clampedOffset(
            CGSize(width: 50, height: 50), scale: 1, videoAspect: 16.0 / 9.0, container: landscape)
        #expect(fitted == .zero)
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
