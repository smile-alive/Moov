import CoreGraphics

struct PanAxisLock {
    enum Axis { case horizontal, vertical }

    static let threshold: CGFloat = 10

    private(set) var axis: Axis?
    /// 判断方向所需的起始位移不计入拖动距离。
    private(set) var origin: CGPoint = .zero

    @discardableResult
    mutating func update(translation: CGPoint) -> Axis? {
        if let axis { return axis }
        guard hypot(translation.x, translation.y) >= Self.threshold else { return nil }
        axis = abs(translation.x) >= abs(translation.y) ? .horizontal : .vertical
        origin = translation
        return axis
    }
}
