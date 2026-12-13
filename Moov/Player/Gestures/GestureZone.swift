import CoreGraphics

enum GestureZone {
    enum Third { case left, middle, right }
    enum Half { case left, right }

    /// 屏幕边缘留给系统手势。
    static let edgeInset: CGFloat = 24

    static func third(of x: CGFloat, width: CGFloat) -> Third {
        guard width > 0 else { return .middle }
        if x < width / 3 { return .left }
        if x < width * 2 / 3 { return .middle }
        return .right
    }

    static func half(of x: CGFloat, width: CGFloat) -> Half {
        x < width / 2 ? .left : .right
    }

    static func isInEdgeBand(_ point: CGPoint, in size: CGSize) -> Bool {
        point.x < edgeInset || point.y < edgeInset
            || point.x > size.width - edgeInset || point.y > size.height - edgeInset
    }
}
