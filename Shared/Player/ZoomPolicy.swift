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

    /// 偏移和锚点都相对容器中心。让捏合开始时手指下的画面内容一直留在两指中心下方。
    static func anchoredOffset(from start: CGSize, startAnchor: CGPoint, anchor: CGPoint, ratio: CGFloat) -> CGSize {
        CGSize(
            width: anchor.x - (startAnchor.x - start.width) * ratio,
            height: anchor.y - (startAnchor.y - start.height) * ratio
        )
    }

    /// 画面超出容器的方向才能偏移，且边缘不离开屏幕边缘；没有超出的方向保持居中。
    static func clampedOffset(_ offset: CGSize, scale: CGFloat, videoAspect: CGFloat?, container: CGSize) -> CGSize {
        var picture = container
        if let videoAspect, videoAspect > 0, container.height > 0 {
            picture =
                container.width / container.height > videoAspect
                ? CGSize(width: container.height * videoAspect, height: container.height)
                : CGSize(width: container.width, height: container.width / videoAspect)
        }
        let limitX = max(0, (picture.width * scale - container.width) / 2)
        let limitY = max(0, (picture.height * scale - container.height) / 2)
        return CGSize(
            width: min(max(offset.width, -limitX), limitX),
            height: min(max(offset.height, -limitY), limitY)
        )
    }

    static func isClose(_ scale: CGFloat, to target: CGFloat, tolerance: CGFloat = 0.01) -> Bool {
        abs(scale - target) <= target * tolerance
    }
}
