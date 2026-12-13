import SwiftUI

struct PlayerBottomBar: View {
    let model: PlayerModel

    private var isFit: Bool { model.pictureMode == .fit }

    var body: some View {
        HStack {
            Text(verbatim: model.file.name)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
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
