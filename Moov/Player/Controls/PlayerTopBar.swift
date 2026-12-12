import SwiftUI

/// 符号为 title3 medium，标签最小 30 pt；加上 glass 样式自带的 padding，每个圆钮 44 pt，
/// 与系统 bar button 一样大。
struct PlayerTopBar: View {
    let model: PlayerModel
    let onClose: () -> Void
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var isLandscape: Bool { verticalSizeClass == .compact }

    var body: some View {
        HStack {
            GlassEffectContainer {
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "xmark").frame(minWidth: 30, minHeight: 30)
                    }
                    .accessibilityLabel("Close")
                    Button(action: togglePictureInPicture) {
                        Image(systemName: model.pictureInPicture.isActive ? "pip.exit" : "pip.enter")
                            .frame(minWidth: 30, minHeight: 30)
                    }
                    .disabled(!model.pictureInPicture.isPossible)
                    .accessibilityLabel(
                        model.pictureInPicture.isActive
                            ? Text("Exit Picture in Picture") : Text("Start Picture in Picture"))
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
            Spacer()
            GlassEffectContainer {
                HStack {
                    Button(action: toggleOrientation) {
                        Image(systemName: isLandscape ? "rectangle.portrait.rotate" : "rectangle.landscape.rotate")
                            .frame(minWidth: 30, minHeight: 30)
                    }
                    .accessibilityLabel(isLandscape ? Text("Rotate to Portrait") : Text("Rotate to Landscape"))
                    Button(action: model.lock) {
                        Image(systemName: "lock.open.fill").frame(minWidth: 30, minHeight: 30)
                    }
                    .accessibilityLabel("Lock Screen")
                    .sensoryFeedback(.impact(weight: .light), trigger: model.isLocked) { _, locked in locked }
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
        }
        .font(.title3.weight(.medium))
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
