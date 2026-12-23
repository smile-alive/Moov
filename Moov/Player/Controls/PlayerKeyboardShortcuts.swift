import SwiftUI

/// 外接键盘的快捷键：空格播放或暂停，左右方向键跳转，Esc 关闭。
/// 不用隐藏的 `keyboardShortcut` 按钮：实测它们会让播放页的控件点不动。
/// 只在 iPad 上接管焦点：实测 iPhone 上播放页拿到焦点后，旋转按钮的方向请求不再生效。
struct PlayerKeyboardShortcuts: ViewModifier {
    let model: PlayerModel
    let onClose: () -> Void

    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focusable(UIDevice.current.userInterfaceIdiom == .pad)
            .focusEffectDisabled()
            .focused($isFocused)
            .onAppear { isFocused = true }
            .onKeyPress(keys: [.space, .leftArrow, .rightArrow, .escape]) { press in
                // 锁定时屏幕上只有解锁按钮可用，键盘也不能绕过。
                guard !model.isLocked else { return .ignored }
                let seconds = PlayerTransportRow.skipSeconds
                switch press.key {
                case .space: model.togglePlayPause()
                case .leftArrow: model.skip(.backward, seconds: seconds, accumulatedTotal: nil)
                case .rightArrow: model.skip(.forward, seconds: seconds, accumulatedTotal: nil)
                default: onClose()
                }
                return .handled
            }
    }
}
