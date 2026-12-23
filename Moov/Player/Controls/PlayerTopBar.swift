import SwiftUI

struct PlayerTopBar: View {
    let model: PlayerModel
    let onClose: () -> Void

    /// iPad 窗口的左上角归系统的窗口控制按钮，隐藏状态栏后它会盖住关闭按钮并接走点击。保留状态栏，系统会把内容让到它下方。
    static let keepsStatusBar = UIDevice.current.userInterfaceIdiom == .pad

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var isLandscape: Bool { model.isLandscape }

    private var canRotate: Bool {
        !PlayerOrientation.ignoresRequests(horizontal: horizontalSizeClass, vertical: verticalSizeClass)
    }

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
                        Label("Lock Screen", systemImage: "lock.open.fill").frame(minWidth: 30, minHeight: 30)
                    }
                    .sensoryFeedback(.impact(weight: .light), trigger: model.isLocked) { _, locked in locked }
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
        }
        .font(.title3.weight(.medium))
        // 标题只给读屏和语音控制用，画面上只显示图标。
        .labelStyle(.iconOnly)
        // iPhone 播放页隐藏了状态栏，在两组按钮中间补上当前时间，贴着按钮顶边，位置接近状态栏。
        .overlay(alignment: .top) {
            if !Self.keepsStatusBar {
                TimelineView(.everyMinute) { context in
                    // 和状态栏一样，12 小时制也不显示上午、下午。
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
        PlayerOrientation.rotate(toLandscape: !isLandscape)
    }

    private func togglePictureInPicture() {
        model.controlsInteracted()
        model.pictureInPicture.toggle()
    }
}
