struct PinchSnap {
    private var last: PlayerModel.PictureMode
    private var reported: Set<PlayerModel.PictureMode> = []

    /// 第一帧回调时双指可能已进入吸附范围，初始模式要取捏合前的值。
    init(startingIn mode: PlayerModel.PictureMode) {
        last = mode
    }

    /// 手指在吸附边界抖动时，每种模式只触发一次反馈。
    mutating func entered(_ mode: PlayerModel.PictureMode) -> Bool {
        defer { last = mode }
        guard mode != last, mode != .custom else { return false }
        return reported.insert(mode).inserted
    }
}
