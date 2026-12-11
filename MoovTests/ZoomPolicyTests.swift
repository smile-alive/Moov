import CoreGraphics
import Testing

@testable import Moov

struct ZoomPolicyTests {
    private let landscape = CGSize(width: 852, height: 393)  // 约 2.17:1
    private let portrait = CGSize(width: 393, height: 852)

    @Test func fillScaleCoversContainer() {
        // 16:9 放进更宽的容器会左右留黑边，放大到宽度填满为止。
        let wide = ZoomPolicy.fillScale(videoAspect: 16.0 / 9.0, container: landscape)
        #expect(abs(wide - (852.0 / 393.0) / (16.0 / 9.0)) < 0.0001)

        // 2.39:1 放进竖屏容器会上下留黑边，放大到高度填满为止。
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
        #expect(ZoomPolicy.snapped(0.5, fillScale: 1.5) == 1)
        #expect(ZoomPolicy.snapped(9, fillScale: 1.5) == 5)
        #expect(ZoomPolicy.clamped(0.2, fillScale: 1.5) == 1)
    }

    @Test func widescreenDefaultsToFill() {
        let fourThree: CGFloat = 4.0 / 3.0
        let sixteenNine: CGFloat = 16.0 / 9.0
        #expect(!ZoomPolicy.defaultsToFill(videoAspect: nil))
        #expect(!ZoomPolicy.defaultsToFill(videoAspect: fourThree))
        #expect(!ZoomPolicy.defaultsToFill(videoAspect: sixteenNine))
        #expect(!ZoomPolicy.defaultsToFill(videoAspect: 1.85))
        #expect(!ZoomPolicy.defaultsToFill(videoAspect: 1.95))
        #expect(ZoomPolicy.defaultsToFill(videoAspect: 2.0))
        #expect(ZoomPolicy.defaultsToFill(videoAspect: 3840.0 / 1608.0))
        #expect(ZoomPolicy.defaultsToFill(videoAspect: 2.39))
        #expect(ZoomPolicy.defaultsToFill(videoAspect: 2.40))
        #expect(!ZoomPolicy.defaultsToFill(videoAspect: 2.5))
        #expect(!ZoomPolicy.defaultsToFill(videoAspect: 2.76))
    }

    @Test func defaultFillOnlyInLandscape() {
        #expect(
            ZoomPolicy.defaultFillScale(videoAspect: 2.39, container: landscape)
                == ZoomPolicy.fillScale(videoAspect: 2.39, container: landscape))
        // 转回竖屏不能放大到约 5.2 倍。
        #expect(ZoomPolicy.defaultFillScale(videoAspect: 2.39, container: portrait) == nil)
        #expect(ZoomPolicy.defaultFillScale(videoAspect: 2.39, container: .zero) == nil)
    }

    @Test func upperClampNeverCutsBelowFill() {
        #expect(ZoomPolicy.clamped(7, fillScale: 6) == 6)
        #expect(ZoomPolicy.snapped(6, fillScale: 6) == 6)
    }
}
