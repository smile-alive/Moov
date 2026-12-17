import SwiftUI

/// 双击跳转提示，出现在对应方向的跳转按钮一侧。
struct SkipHUD: View {
    let direction: PlayerModel.SkipDirection
    let total: Int
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private static let portraitSkipLift: CGFloat = 64

    var body: some View {
        let capsule = Label(
            HUDFormat.skipText(direction, totalSeconds: total),
            systemImage: direction == .backward ? "backward.fill" : "forward.fill"
        )
        .font(.headline)
        .monospacedDigit()
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        // 按钮所在列可能容不下完整的提示文字。
        .fixedSize()
        Group {
            if verticalSizeClass == .regular {
                // 竖屏时按跳转按钮的位置对齐，三等分会使提示贴近屏幕边缘。
                HStack(spacing: 40) {
                    column(direction == .backward) { capsule }.frame(width: 50)
                    Color.clear.frame(width: 54)
                    column(direction == .forward) { capsule }.frame(width: 50)
                }
                .offset(y: -Self.portraitSkipLift)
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
