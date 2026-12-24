import SwiftUI

struct PlayerTransportRow: View {
    let model: PlayerModel

    static let skipSeconds = 10

    // 动画参数取自 iOS 27 系统播放器的实测值。
    private static let glyphIn = Animation.spring(response: 0.513, dampingFraction: 0.612)
    private static let glyphOut = Animation.spring(response: 0.216, dampingFraction: 1)
    private static let spin = Animation.spring(response: 0.541, dampingFraction: 0.775)

    // 间距沿用系统播放器的实测值。双击跳转提示按这些尺寸对齐到按钮上方。
    static let portraitGap: CGFloat = 26
    private static let landscapeGap: CGFloat = 68

    /// 默认字号下的圆直径。手机屏幕上比系统播放器的 64pt 和 92pt 小一档，少遮挡画面；
    /// 宽高都是 regular 时屏幕够大，用系统播放器的尺寸。两种都随 Dynamic Type 一起缩放。
    static func diameters(regular: Bool) -> (skip: CGFloat, play: CGFloat) {
        regular ? (64, 92) : (56, 72)
    }
    /// 玻璃按钮在内容外每侧加 7pt。
    private static let glassPadding = 7.0

    @ScaledMetric(relativeTo: .title2) private var skipScale = 1.0
    @ScaledMetric(relativeTo: .title) private var playScale = 1.0

    @Environment(\.isRegularLayout) private var isRegular
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var backAngle = 0.0
    @State private var forwardAngle = 0.0

    private var gap: CGFloat { model.isLandscape ? Self.landscapeGap : Self.portraitGap }

    private var skipContent: CGFloat { (Self.diameters(regular: isRegular).skip - 2 * Self.glassPadding) * skipScale }
    private var playContent: CGFloat { (Self.diameters(regular: isRegular).play - 2 * Self.glassPadding) * playScale }

    var body: some View {
        GlassEffectContainer(spacing: gap) {
            HStack(spacing: gap) {
                Button(action: skipBack) {
                    skipGlyph("gobackward", angle: backAngle)
                }
                .disabled(!model.acceptsSkip(.backward))
                .accessibilityLabel(Text("Skip Back \(Self.skipSeconds) Seconds"))
                Button(action: model.togglePlayPause) {
                    if model.phase == .ended {
                        Label("Replay", systemImage: "arrow.counterclockwise").font(.body).frame(minHeight: 36)
                    } else if model.isWaiting {
                        ProgressView().frame(width: playContent, height: playContent)
                    } else {
                        ZStack {
                            Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                                .id(model.isPlaying)
                                .transition(glyphTransition)
                        }
                        .font((isRegular ? Font.largeTitle : .title).weight(.medium))
                        .frame(width: playContent, height: playContent)
                    }
                }
                .buttonBorderShape(model.phase == .ended ? .capsule : .circle)
                .accessibilityLabel(
                    model.phase == .ended ? Text("Replay") : (model.isPlaying ? Text("Pause") : Text("Play")))
                Button(action: skipForward) {
                    skipGlyph("goforward", angle: forwardAngle)
                }
                .disabled(!model.acceptsSkip(.forward))
                .accessibilityLabel(Text("Skip Forward \(Self.skipSeconds) Seconds"))
            }
            .font((isRegular ? Font.title : .title2).weight(.medium))
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
        }
    }

    private var glyphTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .scale.combined(with: .opacity).animation(Self.glyphIn),
            removal: .scale.combined(with: .opacity).animation(Self.glyphOut))
    }

    /// 让箭头单独旋转，数字沿用 SF Symbols 的排版。步长须有对应的 `gobackward.N` 和 `goforward.N` 符号。
    private func skipGlyph(_ arrow: String, angle: Double) -> some View {
        ZStack {
            Image(systemName: arrow)
                // 箭头尖高于圆圈，圆心在符号高度的 54% 处。
                .rotationEffect(.degrees(angle), anchor: UnitPoint(x: 0.5, y: 0.54))
                .animation(reduceMotion ? nil : Self.spin, value: angle)
            Image(systemName: "\(arrow).\(Self.skipSeconds)")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.foreground, .clear)
        }
        .frame(width: skipContent, height: skipContent)
    }

    private func skipBack() {
        backAngle -= 360
        model.skip(.backward, seconds: Self.skipSeconds, accumulatedTotal: nil)
    }

    private func skipForward() {
        forwardAngle += 360
        model.skip(.forward, seconds: Self.skipSeconds, accumulatedTotal: nil)
    }
}
