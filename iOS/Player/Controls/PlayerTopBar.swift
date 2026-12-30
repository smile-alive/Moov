import SwiftUI

struct PlayerTopBar: View {
    let model: PlayerModel
    let windowControlsHeight: CGFloat?
    let onClose: () -> Void

    /// iPad 全屏时如果隐藏状态栏，窗口控制按钮会盖住关闭按钮并接走点击。
    static let keepsStatusBar = UIDevice.current.userInterfaceIdiom == .pad

    @Environment(\.isRegularLayout) private var isRegularLayout
    @AppStorage(PlayerSettings.Key.opensInLandscape) private var opensInLandscape = PlayerSettings.Default
        .opensInLandscape

    private var isLandscape: Bool { model.isLandscape }

    private var canRotate: Bool { !PlayerOrientation.ignoresRequests(isRegularLayout: isRegularLayout) }

    private var pictureInPictureTitle: LocalizedStringKey {
        model.pictureInPicture.isActive ? "Exit Picture in Picture" : "Start Picture in Picture"
    }

    private var rotateTitle: LocalizedStringKey { isLandscape ? "Rotate to Portrait" : "Rotate to Landscape" }

    var body: some View {
        HStack {
            GlassEffectContainer {
                HStack {
                    Button(action: onClose) {
                        Label("Close", systemImage: "xmark").frame(minWidth: 30, minHeight: 30)
                    }
                    Button(action: togglePictureInPicture) {
                        Label(
                            pictureInPictureTitle,
                            systemImage: model.pictureInPicture.isActive ? "pip.exit" : "pip.enter"
                        )
                        .frame(minWidth: 30, minHeight: 30)
                    }
                    .disabled(!model.pictureInPicture.isPossible)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
            Spacer()
            GlassEffectContainer {
                HStack {
                    if canRotate {
                        Button(action: toggleOrientation) {
                            Label(
                                rotateTitle,
                                systemImage: isLandscape ? "rectangle.portrait.rotate" : "rectangle.landscape.rotate"
                            )
                            .frame(minWidth: 30, minHeight: 30)
                        }
                    }
                    Button(action: model.lock) {
                        Label("Lock Controls", systemImage: "lock.open.fill").frame(minWidth: 30, minHeight: 30)
                    }
                    .sensoryFeedback(.impact(weight: .light), trigger: model.isLocked) { _, locked in locked }
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
        }
        .padding(.leading, windowControlsHeight == nil ? 0 : 8)
        // 避开 iPad 的窗口控制按钮和 iPhone Duo 外屏的摄像头，两者都在角上。
        .containerCornerOffset(.horizontal, sizeToFit: true)
        .frame(height: windowControlsHeight)
        .font(.title3.weight(.medium))
        // 标题只给读屏和语音控制用，画面上只显示图标。
        .labelStyle(.iconOnly)
        // 隐藏状态栏后，在接近原来的位置补上时间。
        .overlay(alignment: .top) {
            if !Self.keepsStatusBar {
                TimelineView(.everyMinute) { context in
                    // 状态栏在 12 小时制下也不显示上午、下午。
                    Text(context.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
                        .font(.headline.monospacedDigit())
                        .shadow(color: .black.opacity(0.4), radius: 4)
                }
                .allowsHitTesting(false)
            }
        }
    }

    private func toggleOrientation() {
        model.controlsInteracted()
        opensInLandscape = !isLandscape
        PlayerOrientation.rotate(toLandscape: !isLandscape)
    }

    private func togglePictureInPicture() {
        model.controlsInteracted()
        model.pictureInPicture.toggle()
    }
}
