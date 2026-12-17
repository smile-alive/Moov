import SwiftUI

/// 倍速提示的图标：一串三角持续向右移动，像传送带一样表示正在快进。
struct ForwardConveyor: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .headline) private var step = 11.0

    var body: some View {
        if reduceMotion {
            Image(systemName: "forward.fill")
        } else {
            // 动画闭包是 Sendable，先取出当前尺寸。
            let width = step
            // 三个三角整体右移一格后回到起点，三角形状相同，循环处看不出跳变；窗口只露出两格。
            HStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { _ in
                    Image(systemName: "play.fill")
                        .imageScale(.small)
                        .frame(width: step)
                }
            }
            .keyframeAnimator(initialValue: 0.0, repeating: true) { content, progress in
                content.offset(x: width * (progress - 1))
            } keyframes: { _ in
                LinearKeyframe(1.0, duration: 0.6)
            }
            .frame(width: step * 2, alignment: .leading)
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.3),
                        .init(color: .black, location: 0.7), .init(color: .clear, location: 1),
                    ],
                    startPoint: .leading, endPoint: .trailing)
            }
            .accessibilityHidden(true)
        }
    }
}
