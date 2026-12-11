import Foundation

/// 手指移动 10 pt 后一次性判定 pan 是横向还是竖向，判定后不再改变。
struct PanAxisLock {
    enum Axis { case horizontal, vertical }

    static let threshold: CGFloat = 10

    private(set) var axis: Axis?
    /// 锁定瞬间的 translation，作为手势自己的原点，这样前 10 pt 的误差不算移动量。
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
