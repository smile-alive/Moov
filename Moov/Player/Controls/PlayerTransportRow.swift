import SwiftUI

/// 标签最小 frame 加上 glass 样式自带的 padding，跳转圆钮为 50 pt，播放圆钮为 54 pt，前提是符号能放进 frame。
struct PlayerTransportRow: View {
    let model: PlayerModel

    /// 跳转按钮的步长；进度条的 VoiceOver 调节也用它。
    static let skipSeconds = 10

    var body: some View {
        GlassEffectContainer(spacing: 40) {
            HStack(spacing: 40) {
                Button(action: skipBack) {
                    Image(systemName: "gobackward.10").frame(minWidth: 36, minHeight: 36)
                }
                .disabled(!model.acceptsSkip(.backward))
                .accessibilityLabel("Skip Back 10 Seconds")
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
                    Image(systemName: "goforward.10").frame(minWidth: 36, minHeight: 36)
                }
                .disabled(!model.acceptsSkip(.forward))
                .accessibilityLabel("Skip Forward 10 Seconds")
            }
            .font(.title3.weight(.medium))
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
        }
    }

    private func skipBack() {
        model.skip(.backward, seconds: Self.skipSeconds, accumulatedTotal: Self.skipSeconds)
    }

    private func skipForward() {
        model.skip(.forward, seconds: Self.skipSeconds, accumulatedTotal: Self.skipSeconds)
    }
}
