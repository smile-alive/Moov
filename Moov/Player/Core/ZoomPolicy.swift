import CoreGraphics

/// 宿主侧的缩放计算。缩放 1 即 aspect fit；画面按 `container × scale` 居中布局，
/// 所以这里的值都相对于 fit 后的画面。
enum ZoomPolicy {
    static let minimumScale: CGFloat = 1
    static let maximumScale: CGFloat = 5
    /// 松开捏合时，离 fit 或 fill 在这个比例以内就吸附过去。
    static let snapTolerance: CGFloat = 0.1
    /// PRD 2.2 规定 2:1 到 2.40:1 默认填充。两端各放宽一点，吸收编码尺寸和像素宽高比的取整误差
    /// （如 1920×800 是 2.40、3840×1608 是 2.388），但 1.90 和 2.76 这类画幅不会落进来。
    static let defaultFillAspects: ClosedRange<CGFloat> = 1.97...2.45

    static func defaultsToFill(videoAspect: CGFloat?) -> Bool {
        guard let videoAspect else { return false }
        return defaultFillAspects.contains(videoAspect)
    }

    /// fit 后的画面刚好铺满容器时的缩放；宽高比或容器尺寸未知时为 1。
    static func fillScale(videoAspect: CGFloat?, container: CGSize) -> CGFloat {
        guard let videoAspect, videoAspect > 0, container.width > 0, container.height > 0 else { return 1 }
        let containerAspect = container.width / container.height
        return max(videoAspect / containerAspect, containerAspect / videoAspect)
    }

    /// 默认填充的缩放，只在横屏给出；竖屏返回 nil，保持 fit 等转成横屏再填充。
    /// 竖屏里铺满宽银幕要放大约 5 倍，画面只剩中间一小块。
    static func defaultFillScale(videoAspect: CGFloat?, container: CGSize) -> CGFloat? {
        guard container.width > container.height else { return nil }
        return fillScale(videoAspect: videoAspect, container: container)
    }

    /// 上限不会低于 fill 缩放，否则铺满都做不到。
    static func clamped(_ scale: CGFloat, fillScale: CGFloat) -> CGFloat {
        min(max(scale, minimumScale), max(maximumScale, fillScale))
    }

    static func snapped(_ scale: CGFloat, fillScale: CGFloat) -> CGFloat {
        if isClose(scale, to: minimumScale, tolerance: snapTolerance) { return minimumScale }
        if isClose(scale, to: fillScale, tolerance: snapTolerance) { return fillScale }
        return clamped(scale, fillScale: fillScale)
    }

    /// 按相对值比较，这样 fit 和很大的 fill 缩放下，容差的含义一致。
    static func isClose(_ scale: CGFloat, to target: CGFloat, tolerance: CGFloat = 0.01) -> Bool {
        abs(scale - target) <= target * tolerance
    }
}
