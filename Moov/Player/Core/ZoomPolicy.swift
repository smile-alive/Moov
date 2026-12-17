import CoreGraphics

/// 缩放比例以完整显示画面时的尺寸为基准。
enum ZoomPolicy {
    static let fitScale: CGFloat = 1
    static let minimumScale: CGFloat = 0.5
    static let maximumScale: CGFloat = 5
    static let snapTolerance: CGFloat = 0.1

    static func fillScale(videoAspect: CGFloat?, container: CGSize) -> CGFloat {
        guard let videoAspect, videoAspect > 0, container.width > 0, container.height > 0 else { return 1 }
        let containerAspect = container.width / container.height
        return max(videoAspect / containerAspect, containerAspect / videoAspect)
    }

    /// 宽高比差异大时，铺满屏幕可能需要超过常规缩放上限。
    static func clamped(_ scale: CGFloat, fillScale: CGFloat) -> CGFloat {
        min(max(scale, minimumScale), max(maximumScale, fillScale))
    }

    static func snapped(_ scale: CGFloat, fillScale: CGFloat) -> CGFloat {
        if isClose(scale, to: fitScale, tolerance: snapTolerance) { return fitScale }
        if isClose(scale, to: fillScale, tolerance: snapTolerance) { return fillScale }
        return clamped(scale, fillScale: fillScale)
    }

    static func isClose(_ scale: CGFloat, to target: CGFloat, tolerance: CGFloat = 0.01) -> Bool {
        abs(scale - target) <= target * tolerance
    }
}
