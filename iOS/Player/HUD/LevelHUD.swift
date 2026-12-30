import SwiftUI

/// 音量和亮度提示：竖屏为贴边的竖条，横屏为顶部胶囊。
struct LevelHUD<Glyph: View>: View {
    let level: Double
    let edge: HorizontalEdge
    /// iPhone Duo 内屏横竖都是 regular 尺寸类，横竖屏由调用方按画面宽高判断。
    let isLandscape: Bool
    let topInset: CGFloat
    let topClearance: CGFloat
    let controlsVisible: Bool
    @ViewBuilder let glyph: Glyph

    var body: some View {
        let clamped = min(max(level, 0), 1)
        if !isLandscape {
            VStack(spacing: 12) {
                Capsule()
                    .fill(.white.opacity(0.25))
                    .frame(width: 6, height: 140)
                    .overlay(alignment: .bottom) {
                        Capsule().fill(.tint).frame(height: 140 * clamped)
                    }
                icon
            }
            .font(.headline)
            .padding(.vertical, 16)
            .padding(.horizontal, 12)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal)
            .frame(maxWidth: .infinity, alignment: edge == .leading ? .leading : .trailing)
            .accessibilityElement(children: .ignore)
        } else {
            TopCapsule(topInset: topInset, topClearance: topClearance, controlsVisible: controlsVisible) {
                HStack(spacing: 10) {
                    icon
                    ProgressView(value: clamped)
                        .frame(width: 120)
                }
            }
        }
    }

    /// 音量和亮度图标宽度不同，用隐藏的占位图标撑出固定宽度。
    private var icon: some View {
        ZStack {
            Image(systemName: "speaker.wave.3.fill").hidden()
            Image(systemName: "sun.max.fill").hidden()
        }
        .overlay { glyph }
    }
}
