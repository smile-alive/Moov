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
                    speedMenu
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
                    moreMenu
                }
                .font(.title3.weight(.medium))
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
            .opacity(model.isScrubbing ? 0 : 1)
            .allowsHitTesting(!model.isScrubbing)
        }
    }

    private var speedMenu: some View {
        Menu {
            Section("Playback Speed") {
                Picker(
                    "Playback Speed",
                    selection: Binding(get: { model.playbackRate }, set: { model.setPlaybackRate($0) })
                ) {
                    ForEach(PlayerModel.playbackRates, id: \.self) { rate in
                        Text(verbatim: Self.rateText(rate)).tag(rate)
                    }
                }
            }
        } label: {
            Image(systemName: "gauge.with.dots.needle.67percent").frame(minWidth: 30, minHeight: 30)
        }
        .accessibilityLabel("Playback Speed")
        .accessibilityValue(Text(verbatim: Self.rateText(model.playbackRate)))
    }

    private var moreMenu: some View {
        Menu {
            Button("Subtitles", systemImage: "captions.bubble") { present(.subtitles) }
            Button("Audio", systemImage: "waveform") { present(.audio) }
        } label: {
            Image(systemName: "ellipsis").frame(minWidth: 30, minHeight: 30)
        }
        .accessibilityLabel("More")
    }

    private static func rateText(_ rate: Float) -> String {
        String(localized: "\(rate.formatted(.number.precision(.fractionLength(0...2))))×")
    }

    private func present(_ panel: PlayerModel.Panel) {
        model.presentedPanel = panel
    }

    private func togglePictureMode() {
        model.setPictureMode(isFit ? .fill : .fit)
    }
}
