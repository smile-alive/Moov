/// 每次手指移动都取消解码会导致取不到帧。等当前帧完成后只处理最新位置。
struct ScrubPreviewQueue {
    private var isDecoding = false
    private var pending: Double?

    mutating func request(_ seconds: Double) -> Double? {
        guard isDecoding else {
            isDecoding = true
            return seconds
        }
        pending = seconds
        return nil
    }

    mutating func finished() -> Double? {
        let next = pending
        pending = nil
        isDecoding = next != nil
        return next
    }
}
