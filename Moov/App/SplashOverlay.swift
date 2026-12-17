import SwiftUI

/// 首帧与 `UILaunchScreen` 不一致时，切换会闪烁。
struct SplashOverlay: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scale: CGFloat = 1
    @State private var glyphOpacity: Double = 1
    @State private var overlayOpacity: Double = 1

    var body: some View {
        ZStack {
            Color(.launchBackground)
                .mask {
                    Rectangle()
                        .overlay {
                            PlayGlyphShape()
                                .frame(width: PlayGlyphShape.launchCanvas, height: PlayGlyphShape.launchCanvas)
                                .scaleEffect(scale)
                                .blendMode(.destinationOut)
                        }
                        .compositingGroup()
                }
            Image(.launchGlyph)
                .scaleEffect(scale)
                .opacity(glyphOpacity)
        }
        .opacity(overlayOpacity)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task { await play() }
    }

    private func play() async {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.2)) {
                overlayOpacity = 0
            } completion: {
                onFinish()
            }
            return
        }
        // 先在启动画面上停一拍，再开始收缩。
        try? await Task.sleep(for: .seconds(0.15))
        withAnimation(.easeInOut(duration: 0.2)) {
            scale = 0.85
        } completion: {
            zoomThrough()
        }
    }

    private func zoomThrough() {
        // 三角形最后才覆盖右侧两角，淡出可以提前消除残留的底色。
        withAnimation(.easeIn(duration: 0.45)) { scale = 60 }
        withAnimation(.easeOut(duration: 0.12)) { glyphOpacity = 0 }
        withAnimation(.easeOut(duration: 0.15).delay(0.3)) {
            overlayOpacity = 0
        } completion: {
            onFinish()
        }
    }
}
