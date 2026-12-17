import SwiftUI

/// 顶部居中的玻璃胶囊容器，横屏时避开顶部控制栏。
struct TopCapsule<Content: View>: View {
    /// 控件显示时需要让到顶栏下方的高度。
    let topClearance: CGFloat
    let controlsVisible: Bool
    @ViewBuilder let content: Content
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        content
            .font(.headline)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .padding(.top, verticalSizeClass == .compact ? PlayerControlsLayer.landscapeTopInset : 0)
            // 竖屏时顶栏两组按钮之间放不下浮层，控件显示时移到顶栏下方。
            .padding(.top, topClearance)
            .animation(.easeInOut(duration: 0.2), value: controlsVisible)
            .frame(maxHeight: .infinity, alignment: .top)
            .accessibilityElement(children: .ignore)
    }
}
