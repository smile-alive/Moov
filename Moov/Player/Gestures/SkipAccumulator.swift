import Foundation

/// 累计窗口内同一侧连续的跳过点击，用于「+20 s」HUD。
struct SkipAccumulator {
    static let window: TimeInterval = 0.6

    private var direction: PlayerModel.SkipDirection?
    private var lastTap: TimeInterval?
    private(set) var total = 0

    func continues(_ direction: PlayerModel.SkipDirection, at time: TimeInterval) -> Bool {
        guard let lastTap else { return false }
        return self.direction == direction && time - lastTap <= Self.window
    }

    /// 一次双击跳过后的窗口内，落在同一侧三分之一的点击直接再加一档；nil 表示照常交给单击和双击。
    func continuation(in third: GestureZone.Third, at time: TimeInterval) -> PlayerModel.SkipDirection? {
        let direction: PlayerModel.SkipDirection? =
            switch third {
            case .left: .backward
            case .right: .forward
            case .middle: nil
            }
        guard let direction, continues(direction, at: time) else { return nil }
        return direction
    }

    /// `time` 可以用任意单调时钟，单位秒。
    mutating func register(_ direction: PlayerModel.SkipDirection, step: Int, at time: TimeInterval) -> Int {
        if continues(direction, at: time) {
            total += step
        } else {
            total = step
        }
        self.direction = direction
        lastTap = time
        return total
    }
}
