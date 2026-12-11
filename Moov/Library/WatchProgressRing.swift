import SwiftUI

/// 视频行右侧的观看进度，画成空心圆环，在浅色底环上按进度描出一段弧。
/// 不在环里填扇形，因为描边加扇形是系统的下载进度样式，会被读成「正在下载」。
/// 自己画而不使用 `CircularProgressViewStyle`，按文档，macOS 之外的 App 里确定进度的 circular 样式会退回成转圈。
/// 只做装饰，读屏的「已看 x%」由行自己给出。
struct WatchProgressRing: View {
    /// 0...1。
    let progress: Double

    @ScaledMetric(relativeTo: .body) private var diameter = 18.0

    var body: some View {
        // 跟着字号放大，但封顶，避免辅助功能字号下圆环太大抢掉文件名的宽度。
        let size = min(diameter, 30).rounded()
        let lineWidth = max(2.5, size / 7)
        ZStack {
            Circle()
                .strokeBorder(.tint.opacity(0.25), lineWidth: lineWidth)
            Circle()
                .inset(by: lineWidth / 2)
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(.tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
