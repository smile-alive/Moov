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
                        Label(pictureModeTitle, systemImage: pictureModeSymbol)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(minWidth: 30, minHeight: 30)
                    }
                    .disabled(model.pictureInPicture.isActive)
                    moreMenu
                }
                .font(.title3.weight(.medium))
                // 标题只给读屏和语音控制用，画面上只显示图标。
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
            .opacity(model.isScrubbing ? 0 : 1)
            .allowsHitTesting(!model.isScrubbing)
        }
    }

    /// 捏合出的自定义倍数既不是适应也不是填充，按钮改为回到默认的适应。
    private var pictureModeSymbol: String {
        switch model.pictureMode {
        case .fit: "arrow.up.left.and.arrow.down.right"
        case .fill: "arrow.down.right.and.arrow.up.left"
        case .custom: "arrow.counterclockwise"
        }
    }

    private var pictureModeTitle: LocalizedStringKey {
        switch model.pictureMode {
        case .fit: "Fill Screen"
        case .fill: "Fit to Screen"
        case .custom: "Reset Zoom"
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
            Label("Playback Speed", systemImage: "gauge.with.dots.needle.67percent")
                .frame(minWidth: 30, minHeight: 30)
        }
        .accessibilityValue(Text(verbatim: Self.rateText(model.playbackRate)))
    }

    private var moreMenu: some View {
        Menu {
            Button("Subtitles", systemImage: "captions.bubble") { present(.subtitles) }
            Button("Audio", systemImage: "waveform") { present(.audio) }
        } label: {
            Label("More", systemImage: "ellipsis").frame(minWidth: 30, minHeight: 30)
        }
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
