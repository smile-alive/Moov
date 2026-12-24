import SwiftUI

/// 双击跳转提示，出现在对应方向的跳转按钮一侧。
struct SkipHUD: View {
    let direction: PlayerModel.SkipDirection
    let total: Int
    /// iPhone Duo 内屏横竖都是 regular 尺寸类，横竖屏由调用方按画面宽高判断。
    let isLandscape: Bool

    // 和中间一排按钮用同样的尺寸，才能对齐到跳转按钮正上方。
    @ScaledMetric(relativeTo: .title2) private var skipScale = 1.0
    @ScaledMetric(relativeTo: .title) private var playScale = 1.0
    @Environment(\.isRegularLayout) private var isRegularLayout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var diameters: (skip: CGFloat, play: CGFloat) {
        PlayerTransportRow.diameters(regular: isRegularLayout)
    }
    private var skipDiameter: CGFloat { diameters.skip * skipScale }
    private var playDiameter: CGFloat { diameters.play * playScale }

    /// 提示条中心高于按钮中心的距离：半个按钮高度，加上提示条半高和约 19pt 间隔。
    private var portraitLift: CGFloat { skipDiameter / 2 + 39 }

    var body: some View {
        let capsule = Label(
            HUDFormat.skipText(direction, totalSeconds: total),
            systemImage: direction == .backward ? "backward.fill" : "forward.fill"
        )
        .font(.headline)
        .monospacedDigit()
        .contentTransition(.numericText(value: Double(total)))
        .animation(reduceMotion ? nil : .snappy, value: total)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        // 按钮所在列可能容不下完整的提示文字。
        .fixedSize()
        Group {
            if !isLandscape {
                // 竖屏时按跳转按钮的位置对齐，三等分会使提示贴近屏幕边缘。
                HStack(spacing: PlayerTransportRow.portraitGap) {
                    column(direction == .backward) { capsule }.frame(width: skipDiameter)
                    Color.clear.frame(width: playDiameter)
                    column(direction == .forward) { capsule }.frame(width: skipDiameter)
                }
                .offset(y: -portraitLift)
            } else {
                HStack(spacing: 0) {
                    column(direction == .backward) { capsule }
                    Color.clear.frame(maxWidth: .infinity)
                    column(direction == .forward) { capsule }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            direction == .backward ? Text("Back \(total) seconds") : Text("Forward \(total) seconds"))
    }

    private func column<Content: View>(_ active: Bool, @ViewBuilder _ content: () -> Content) -> some View {
        Group {
            if active { content() } else { Color.clear }
        }
        .frame(maxWidth: .infinity)
    }
}
