import SwiftUI

/// 冷启动时盖在片库上的开场动画：播放三角先回弹，再放大成镂空，片库从三角里露出来。
/// 首帧必须和系统启动屏（project.yml 的 UILaunchScreen）逐像素一致，否则切换时会闪一下。
struct SplashOverlay: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scale: CGFloat = 1
    @State private var glyphOpacity: Double = 1
    @State private var overlayOpacity: Double = 1

    var body: some View {
        ZStack {
            Color("LaunchBackground")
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
            Image("LaunchGlyph")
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
            withAnimation(.easeOut(duration: 0.2)) { overlayOpacity = 0 }
            try? await Task.sleep(for: .seconds(0.2))
            onFinish()
            return
        }
        try? await Task.sleep(for: .seconds(0.15))
        withAnimation(.easeInOut(duration: 0.2)) { scale = 0.85 }
        try? await Task.sleep(for: .seconds(0.2))
        // 三角形的斜边要放到很大才能盖住屏幕右侧两个角，所以末段再淡出收尾，不让蓝色残角停留。
        withAnimation(.easeIn(duration: 0.45)) { scale = 60 }
        withAnimation(.easeOut(duration: 0.12)) { glyphOpacity = 0 }
        try? await Task.sleep(for: .seconds(0.3))
        withAnimation(.easeOut(duration: 0.15)) { overlayOpacity = 0 }
        try? await Task.sleep(for: .seconds(0.15))
        onFinish()
    }
}
