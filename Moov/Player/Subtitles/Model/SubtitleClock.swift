import Foundation

/// 软解时引擎每秒只更新 4 次播放时间，字幕切换需要估算两次回调之间的时间。
struct SubtitleClock {
    /// 限制外推时长，避免引擎卡住后字幕继续播放。
    static let maxExtrapolation = 0.5

    private var source = 0.0
    private var anchor = Date.distantPast
    private(set) var isRunning = false

    mutating func tick(_ sourceTime: Double, at date: Date) {
        source = sourceTime
        anchor = date
    }

    /// 按原速外推，2 倍速播放时字幕最多滞后一个回调间隔。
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
