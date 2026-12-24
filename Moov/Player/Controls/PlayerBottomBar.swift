import SwiftUI

struct PlayerBottomBar: View {
    @Bindable var model: PlayerModel

    @Environment(\.isRegularLayout) private var isRegular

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
                    if isRegular {
                        panelButton(.subtitles, title: "Subtitles", systemImage: "captions.bubble")
                        panelButton(.audio, title: "Audio", systemImage: "waveform")
                    }
                    // 面板会继承字号，所以逐个限制按钮，不加在整行上。
                    speedMenu
                        .dynamicTypeSize(PlayerControlsLayer.typeSizes)
                    Button(action: togglePictureMode) {
                        Label(pictureModeTitle, systemImage: pictureModeSymbol)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(minWidth: 30, minHeight: 30)
                    }
                    .dynamicTypeSize(PlayerControlsLayer.typeSizes)
                    .disabled(model.pictureInPicture.isActive)
                    if !isRegular {
                        moreMenu
                            .dynamicTypeSize(PlayerControlsLayer.typeSizes)
                            .popover(item: $model.presentedPanel) { PlayerPanel(model: model, panel: $0) }
                    }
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

    /// 捏合出的自定义倍数既不是适应也不是填充，按钮改为回到适应。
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
                    selection: $model.playbackRate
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

    /// popover 的箭头指向它所挂的视图，所以每个按钮各挂一个。
    private func panelButton(_ panel: PlayerModel.Panel, title: LocalizedStringKey, systemImage: String) -> some View {
        Button {
            present(panel)
        } label: {
            Label(title, systemImage: systemImage).frame(minWidth: 30, minHeight: 30)
        }
        .dynamicTypeSize(PlayerControlsLayer.typeSizes)
        .popover(
            isPresented: Binding(
                get: { model.presentedPanel == panel },
                set: { if !$0, model.presentedPanel == panel { model.presentedPanel = nil } }
            )
        ) {
            PlayerPanel(model: model, panel: panel, isPopover: true)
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
