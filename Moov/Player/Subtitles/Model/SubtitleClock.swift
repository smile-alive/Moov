import Foundation

/// 平滑引擎粗粒度的 `sourceTime` 回调（软解 4 Hz，原生 10 Hz），让字幕按帧切换而不是按回调切换。
struct SubtitleClock {
    /// 最后一次回调之后最多外推的时长，引擎卡住时字幕不能继续往前走。
    static let maxExtrapolation = 0.5

    private var source = 0.0
    private var anchor = Date.distantPast
    private(set) var isRunning = false

    mutating func tick(_ sourceTime: Double, at date: Date) {
        source = sourceTime
        anchor = date
    }

    /// 只在引擎播放时走。按 1x 外推，所以 2x 倍速最多偏差一个回调间隔。
    mutating func setRunning(_ running: Bool, at date: Date) {
        guard running != isRunning else { return }
        source = sourceTime(at: date)
        anchor = date
        isRunning = running
    }

    func sourceTime(at date: Date) -> Double {
        guard isRunning else { return source }
        return source + min(max(date.timeIntervalSince(anchor), 0), Self.maxExtrapolation)
    }
}
