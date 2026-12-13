import SwiftUI

/// 标签最小 frame 加上 glass 样式自带的 padding，跳转圆钮为 50 pt，播放圆钮为 54 pt，前提是符号能放进 frame。
struct PlayerTransportRow: View {
    let model: PlayerModel

    /// 跳转按钮的步长；进度条的 VoiceOver 调节也用它。
    static let skipSeconds = 10

    // 以下曲线取自 iOS 27 系统播放器的实测值。系统图标是私有动画包，这里只复现缩放、淡入淡出和旋转曲线。
    private static let glyphIn = Animation.spring(response: 0.513, dampingFraction: 0.612)
    private static let glyphOut = Animation.spring(response: 0.216, dampingFraction: 1)
    private static let spin = Animation.spring(response: 0.541, dampingFraction: 0.775)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var backAngle = 0.0
    @State private var forwardAngle = 0.0

    var body: some View {
        GlassEffectContainer(spacing: 40) {
            HStack(spacing: 40) {
                // 和 Safari 播放器一样不弹秒数浮层，只让箭头转一圈。
                Button(action: skipBack) {
                    skipGlyph("gobackward", angle: backAngle)
                }
                .disabled(!model.acceptsSkip(.backward))
                .accessibilityLabel(Text("Skip Back \(Self.skipSeconds) Seconds"))
                Button(action: model.togglePlayPause) {
                    if model.phase == .ended {
                        Label("Replay", systemImage: "arrow.counterclockwise").font(.body).frame(minHeight: 36)
                    } else if model.isWaiting {
                        ProgressView().frame(minWidth: 40, minHeight: 40)
                    } else {
                        // 系统播放器里旧图标快速缩小淡出，新图标从 0 弹出。
                        ZStack {
                            Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                                .id(model.isPlaying)
                                .transition(glyphTransition)
                        }
                        .font(.title)
                        .frame(minWidth: 40, minHeight: 40)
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
            .font(.title3.weight(.medium))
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

    /// 只转箭头，秒数不动。角度只增不减，连点时每次在当前位置上再加一圈，动画不会被打断回退。
    /// 秒数取自 `gobackward.N` 符号本身（把箭头层涂成透明），位置和字重与系统一致；
    /// SF Symbols 只有 5、10、15、30、45、60、75、90 这几档。
    private func skipGlyph(_ arrow: String, angle: Double) -> some View {
        ZStack {
            Image(systemName: arrow)
                // 箭头尖伸出圆圈上沿，图片中心比圆心高；按符号像素算得圆心在排版框高度 54% 处，绕圆心转才不晃。
                .rotationEffect(.degrees(angle), anchor: UnitPoint(x: 0.5, y: 0.54))
                .animation(reduceMotion ? nil : Self.spin, value: angle)
            Image(systemName: "\(arrow).\(Self.skipSeconds)")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.foreground, .clear)
        }
        .frame(minWidth: 36, minHeight: 36)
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
