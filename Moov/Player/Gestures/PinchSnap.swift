/// 一次捏合里的吸附触感，捏进「适应」或「填充」的吸附范围时报告一次。
struct PinchSnap {
    private var last: PlayerModel.PictureMode
    private var reported: Set<PlayerModel.PictureMode> = []

    /// `mode` 是起手前画面所在的模式。不能拿捏合的第一帧当起点，因为
    /// 手势开始时两指已经移动了一段，第一帧可能已经进了吸附范围。
    init(startingIn mode: PlayerModel.PictureMode) {
        last = mode
    }

    /// 每帧传入松手后会吸附到的模式；刚进入「适应」或「填充」时返回 true。
    /// 每个模式一次捏合只报告一次，因为吸附没有回差，手指停在吸附范围边缘时模式会来回切换。
    mutating func entered(_ mode: PlayerModel.PictureMode) -> Bool {
        defer { last = mode }
        guard mode != last, mode != .custom else { return false }
        return reported.insert(mode).inserted
    }
}
