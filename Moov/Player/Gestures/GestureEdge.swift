struct GestureEdge {
    /// 手指离开端点一段距离后才恢复触感，防止轻微抖动反复触发。
    let rearmDistance: Double
    private var armed: Bool

    init(start: Double, max upper: Double, rearmDistance: Double) {
        self.rearmDistance = rearmDistance
        armed = Self.isClear(start, of: upper, by: rearmDistance)
    }

    mutating func reached(_ value: Double, max upper: Double) -> Bool {
        if value <= 0 || value >= upper {
            defer { armed = false }
            return armed
        }
        if Self.isClear(value, of: upper, by: rearmDistance) { armed = true }
        return false
    }

    private static func isClear(_ value: Double, of upper: Double, by distance: Double) -> Bool {
        // 严格比较可排除时长未知时的零长度区间。
        value > distance && value < upper - distance
    }
}
