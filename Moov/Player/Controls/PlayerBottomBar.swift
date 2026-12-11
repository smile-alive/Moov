import SwiftUI

/// 符号为 title3 medium，标签最小 30 pt；加上 glass 样式自带的 padding，每个圆钮 44 pt，
/// 与系统 bar button 的高度一致。
struct PlayerBottomBar: View {
    let model: PlayerModel

    private var isFit: Bool { model.pictureMode == .fit }

    var body: some View {
        HStack {
            // 文件名直接压在底部蒙层上，不套玻璃。
            Text(verbatim: model.file.name)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
                // 只用于显示：点击会穿透到手势 overlay。
                .allowsHitTesting(false)
                .opacity(model.isScrubbing ? 0 : 1)
            Spacer(minLength: 0)
            GlassEffectContainer {
                HStack {
                    Button(action: { present(.subtitles) }) {
                        Image(systemName: "captions.bubble").frame(minWidth: 30, minHeight: 30)
                    }
                    .accessibilityLabel("Subtitles")
                    Button(action: { present(.audio) }) {
                        Image(systemName: "waveform").frame(minWidth: 30, minHeight: 30)
                    }
                    .accessibilityLabel("Audio")
                    Button(action: togglePictureMode) {
                        Image(
                            systemName: isFit
                                ? "arrow.up.left.and.arrow.down.right"
                                : "arrow.down.right.and.arrow.up.left"
                        )
                        .frame(minWidth: 30, minHeight: 30)
                    }
                    // 画中画按画面确定窗口大小，运行期间画面保持 fit，model 也会拒绝。
                    .disabled(model.pictureInPicture.isActive)
                    .accessibilityLabel(isFit ? Text("Fill Screen") : Text("Fit to Screen"))
                }
                .font(.title3.weight(.medium))
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
            .opacity(model.isScrubbing ? 0 : 1)
            .allowsHitTesting(!model.isScrubbing)
        }
    }

    private func present(_ panel: PlayerModel.Panel) {
        model.presentedPanel = panel
    }

    private func togglePictureMode() {
        model.setPictureMode(isFit ? .fill : .fit)
    }
}
