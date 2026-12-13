import Foundation

struct SkipAccumulator {
    static let window: TimeInterval = 0.6

    private var direction: PlayerModel.SkipDirection?
    private var lastTap: TimeInterval?
    private(set) var total = 0

    func continues(_ direction: PlayerModel.SkipDirection, at time: TimeInterval) -> Bool {
        guard let lastTap else { return false }
        return self.direction == direction && time - lastTap <= Self.window
    }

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

    /// 同一组点击须使用同一单调时钟，单位为秒。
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
