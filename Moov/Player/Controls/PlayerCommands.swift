import SwiftUI

/// 播放页向菜单栏提供的操作对象。
struct PlayerCommandTarget {
    let model: PlayerModel
    let close: () -> Void
}

extension FocusedValues {
    @Entry var playerCommandTarget: PlayerCommandTarget?
}

/// 外接键盘的快捷键放进菜单栏的「播放」菜单：iPad 上按住 Command 能看到它们，iPhone 接键盘时同样生效。
/// 不用播放页里的 `onKeyPress`：它要让播放页拿到焦点，实测 iPhone 上拿到焦点后旋转按钮的方向请求不再生效。
struct PlayerCommands: Commands {
    @FocusedValue(\.playerCommandTarget) private var target

    private var model: PlayerModel? { target?.model }
    /// 锁定时屏幕上只有解锁按钮可用，键盘也不能绕过。
    private var isActive: Bool { model.map { !$0.isLocked } ?? false }

    var body: some Commands {
        CommandMenu("Playback") {
            Button(model?.isPlaying == true ? "Pause" : "Play") { model?.togglePlayPause() }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(!isActive)
            Button("Skip Back \(PlayerTransportRow.skipSeconds) Seconds") { skip(.backward) }
                .keyboardShortcut(.leftArrow, modifiers: [])
                .disabled(model?.acceptsSkip(.backward) != true)
            Button("Skip Forward \(PlayerTransportRow.skipSeconds) Seconds") { skip(.forward) }
                .keyboardShortcut(.rightArrow, modifiers: [])
                .disabled(model?.acceptsSkip(.forward) != true)
            Divider()
            Button("Close") { target?.close() }
                .keyboardShortcut(.escape, modifiers: [])
                .disabled(!isActive)
        }
    }

    private func skip(_ direction: PlayerModel.SkipDirection) {
        model?.skip(direction, seconds: PlayerTransportRow.skipSeconds, accumulatedTotal: nil)
    }
}
