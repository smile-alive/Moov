import CoreGraphics

/// 把横向拖动映射为播放位置：整个屏幕宽度对应 `min(duration, 180 s)`。
enum SeekGestureMath {
    static let maxSpan: Double = 180

    static func target(start: Double, translation: CGFloat, width: CGFloat, duration: Double) -> Double {
        guard width > 0, duration > 0 else { return start }
        let span = min(duration, maxSpan)
        return min(max(start + Double(translation / width) * span, 0), duration)
    }
}
