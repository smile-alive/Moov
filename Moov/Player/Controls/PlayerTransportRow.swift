import SwiftUI

/// 标签最小 frame 加上 glass 样式自带的 padding，跳转圆钮为 50 pt，播放圆钮为 54 pt，前提是符号能放进 frame。
struct PlayerTransportRow: View {
    let model: PlayerModel

    /// 跳转按钮的步长；进度条的 VoiceOver 调节也用它。按钮图标按它取 `gobackward.N`，
    /// SF Symbols 只有 5、10、15、30、45、60、75、90 这几档。
    static let skipSeconds = 10

    @State private var backTaps = 0
    @State private var forwardTaps = 0

    var body: some View {
        GlassEffectContainer(spacing: 40) {
            HStack(spacing: 40) {
                // 和 Safari 播放器一样不弹秒数浮层，只让箭头转一圈。
                Button(action: skipBack) {
                    Image(systemName: "gobackward.\(Self.skipSeconds)")
                        .symbolEffect(.rotate.counterClockwise.byLayer, value: backTaps)
                        .frame(minWidth: 36, minHeight: 36)
                }
                .disabled(!model.acceptsSkip(.backward))
                .accessibilityLabel(Text("Skip Back \(Self.skipSeconds) Seconds"))
                Button(action: model.togglePlayPause) {
                    if model.phase == .ended {
                        Label("Replay", systemImage: "arrow.counterclockwise").font(.body).frame(minHeight: 36)
                    } else if model.isWaiting {
                        ProgressView().frame(minWidth: 40, minHeight: 40)
                    } else {
                        Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title)
                            .frame(minWidth: 40, minHeight: 40)
                    }
                }
                .buttonBorderShape(model.phase == .ended ? .capsule : .circle)
                .accessibilityLabel(
                    model.phase == .ended ? Text("Replay") : (model.isPlaying ? Text("Pause") : Text("Play")))
                Button(action: skipForward) {
                    Image(systemName: "goforward.\(Self.skipSeconds)")
                        .symbolEffect(.rotate.clockwise.byLayer, value: forwardTaps)
                        .frame(minWidth: 36, minHeight: 36)
                }
                .disabled(!model.acceptsSkip(.forward))
                .accessibilityLabel(Text("Skip Forward \(Self.skipSeconds) Seconds"))
            }
            .font(.title3.weight(.medium))
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
        }
    }

    private func skipBack() {
        backTaps += 1
        model.skip(.backward, seconds: Self.skipSeconds, accumulatedTotal: nil)
    }

    private func skipForward() {
        forwardTaps += 1
        model.skip(.forward, seconds: Self.skipSeconds, accumulatedTotal: nil)
    }
}
