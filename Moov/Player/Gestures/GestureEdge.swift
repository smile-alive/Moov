/// 一次连续手势（拖进度、调亮度、调音量）里「碰到范围两端」的判断，用来决定要不要给一次触感。
/// 范围的下限是 0，上限每帧传入（拖进度时时长可能更新）。
struct GestureEdge {
    /// 离开端点超过这个距离才算离开，之后再碰到才报告下一次。
    /// 没有这段回差的话，手指停在端点的临界位置微微抖动就会连着报告。
    let rearmDistance: Double
    private var armed: Bool

    /// 起手就在端点（或贴着端点、不到回差的距离）时不报告，因为往外推本来就推不动。
    init(start: Double, max upper: Double, rearmDistance: Double) {
        self.rearmDistance = rearmDistance
        armed = Self.isClear(start, of: upper, by: rearmDistance)
    }

    /// 每帧传入手势的当前值；刚碰到任一端时返回 true，停在端点不重复。
    mutating func reached(_ value: Double, max upper: Double) -> Bool {
        if value <= 0 || value >= upper {
            defer { armed = false }
            return armed
        }
        if Self.isClear(value, of: upper, by: rearmDistance) { armed = true }
        return false
    }

    private static func isClear(_ value: Double, of upper: Double, by distance: Double) -> Bool {
        // 必须严格比较，范围为空（时长未知，上限为 0）时才不会算成离开，也就不会报告。
        value > distance && value < upper - distance
    }
}
