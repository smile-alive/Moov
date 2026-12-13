import SwiftUI

/// iOS 的圆形 ProgressView 会显示转圈动画，扇形又容易与下载进度混淆。
struct WatchProgressRing: View {
    let progress: Double

    @ScaledMetric(relativeTo: .body) private var diameter = 18.0

    var body: some View {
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
