import CoreGraphics

/// 触点落在屏幕的哪个区域：双击按三等分，竖向滑动按二等分，边缘带留给系统手势。
enum GestureZone {
    enum Third { case left, middle, right }
    enum Half { case left, right }

    /// 起点落在这个边缘带内的 pan 交给系统处理（home indicator、返回滑动、Control Center）。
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
