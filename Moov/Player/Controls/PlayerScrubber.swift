import SwiftUI

/// 无 thumb 的系统 slider，两端是已播放和剩余时间。拖动是相对的，所以可以从线上任意位置开始拖。
struct PlayerScrubber: View {
    let model: PlayerModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var upperBound: Double { max(model.duration, 1) }

    var body: some View {
        Group {
            // 辅助功能字号下两段时间能占掉大半行宽，把它们放到 slider 上方一行。
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 4) {
                    HStack {
                        elapsed
                        Spacer(minLength: 12)
                        remaining
                    }
                    slider
                }
            } else {
                HStack(spacing: 12) {
                    elapsed
                    slider
                    remaining
                }
            }
        }
        .font(.caption.weight(.medium))
        .monospacedDigit()
    }

    // slider 的 accessibilityValue 已经读出时间，两端的文字不再单独朗读。
    private var elapsed: some View {
        Text(verbatim: TimeFormat.clock(model.currentTime))
            .accessibilityHidden(true)
    }

    private var remaining: some View {
        Text(verbatim: TimeFormat.remaining(current: model.currentTime, duration: model.duration))
            .accessibilityHidden(true)
    }

    private var slider: some View {
        Slider(value: position, in: 0...upperBound, onEditingChanged: editingChanged)
            .sliderThumbVisibility(.hidden)
            .tint(.white)
            .frame(minHeight: 44)
            .disabled(!model.canSeek)
            .accessibilityLabel("Playback Position")
            .accessibilityValue(
                Text(verbatim: HUDFormat.spokenPosition(current: model.currentTime, duration: model.duration))
            )
            // VoiceOver 上下轻扫不一定走 onEditingChanged，绕开拖动状态机，按跳转按钮的步长跳。
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: skip(.forward)
                case .decrement: skip(.backward)
                @unknown default: break
                }
            }
    }

    private var position: Binding<Double> {
        Binding(
            get: { min(max(model.currentTime, 0), upperBound) },
            set: { model.scrubChanged(to: $0) }
        )
    }

    private func skip(_ direction: PlayerModel.SkipDirection) {
        model.skip(direction, seconds: PlayerTransportRow.skipSeconds, accumulatedTotal: PlayerTransportRow.skipSeconds)
    }

    // 交互被取消时也会以 false 触发；这条路径提交最后一个值，也就是用户最后看到的值。
    // view 销毁时由 PlayerControlsLayer 显式取消。
    private func editingChanged(_ editing: Bool) {
        if editing {
            model.scrubBegan()
        } else {
            model.scrubEnded(commit: true)
        }
    }
}
