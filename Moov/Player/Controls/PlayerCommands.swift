import SwiftUI

struct PlayerCommandTarget {
    let model: PlayerModel
    let close: () -> Void
}

extension FocusedValues {
    @Entry var playerCommandTarget: PlayerCommandTarget?
}

/// 不用 `onKeyPress`：它要求播放页取得焦点，实测 iPhone 上取得焦点后旋转按钮失效。
struct PlayerCommands: Commands {
    @FocusedValue(\.playerCommandTarget) private var target

    private var model: PlayerModel? { target?.model }
    /// 键盘不能绕过屏幕锁定。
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
