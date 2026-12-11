/// 同一时间只解码一帧，后面只记最新的目标：拖动时每次 pan 更新都会请求一帧，
/// 每次都取消正在进行的解码，就一帧也解不完。
struct ScrubPreviewQueue {
    private var isDecoding = false
    private var pending: Double?

    /// 需要立即开始解码时，返回要解码的目标。
    mutating func request(_ seconds: Double) -> Double? {
        guard isDecoding else {
            isDecoding = true
            return seconds
        }
        pending = seconds
        return nil
    }

    /// 解码期间若有新目标到达，返回下一个要解码的目标。
    mutating func finished() -> Double? {
        let next = pending
        pending = nil
        isDecoding = next != nil
        return next
    }
}
