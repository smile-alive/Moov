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
                                .frame(width: PlayGlyphShape.canvas, height: PlayGlyphShape.canvas)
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

/// design/app-icon/simple/play.svg 的同一个圆角三角形，画布 1024 缩放到启动图的 240 pt。
private struct PlayGlyphShape: Shape {
    static let canvas: CGFloat = 240

    func path(in rect: CGRect) -> Path {
        let unit = rect.width / 1024
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * unit, y: rect.minY + y * unit)
        }
        // 三条直边延长后的交点；SVG 里每个角是半径 66 的圆弧，和这三条边相切。
        let top = point(352.5, 267.6)
        let tip = point(775.9, 512)
        let bottom = point(352.5, 756.4)
        let radius = 66 * unit
        var path = Path()
        path.move(to: point(352.5, 512))
        path.addArc(tangent1End: top, tangent2End: tip, radius: radius)
        path.addArc(tangent1End: tip, tangent2End: bottom, radius: radius)
        path.addArc(tangent1End: bottom, tangent2End: top, radius: radius)
        path.closeSubpath()
        return path
    }
}
