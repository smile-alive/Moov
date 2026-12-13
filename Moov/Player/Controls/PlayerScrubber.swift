import SwiftUI

/// 无 thumb 的进度条，两端是已播放和剩余时间。拖动是相对的，所以可以从线上任意位置开始拖。
/// 不用系统 Slider：iOS 26 的无 thumb slider 快速拖动后会带惯性继续走，快速轻扫时还可能不回调开始编辑，
/// 控件的自动隐藏计时就没被停掉。
struct PlayerScrubber: View {
    let model: PlayerModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var dragStartTime: Double?
    @GestureState private var isDragging = false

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
    // 位数变化（9:59 到 10:00）会改变文字宽度，进度条跟着伸缩抖动；按本片最长的写法占好宽度。
    // 刚打开时 duration 还是 0，至少按「0:00:00」占位，加载完不再变宽。
    private var widestTime: Double { max(model.duration, 3600) }

    private var elapsed: some View {
        ZStack(alignment: .leading) {
            Text(verbatim: TimeFormat.clock(widestTime)).hidden()
            Text(verbatim: TimeFormat.clock(model.currentTime))
        }
        .accessibilityHidden(true)
    }

    private var remaining: some View {
        ZStack(alignment: .trailing) {
            Text(verbatim: TimeFormat.remaining(current: 0, duration: widestTime)).hidden()
            Text(verbatim: TimeFormat.remaining(current: model.currentTime, duration: model.duration))
        }
        .accessibilityHidden(true)
    }

    private var slider: some View {
        GeometryReader { proxy in
            let fraction = min(max(model.currentTime, 0), upperBound) / upperBound
            // 已播部分是整条长度的胶囊往左平移，再裁进底条：右端始终是圆头，接近 0 时也不会挤成一条竖线。
            Capsule()
                .fill(.white.opacity(0.3))
                .overlay {
                    Capsule().fill(.white).offset(x: -proxy.size.width * (1 - fraction))
                }
                .clipShape(.capsule)
                .frame(height: isDragging ? 8 : 6)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
                .gesture(drag(width: proxy.size.width))
        }
        .frame(height: 44)
        // 系统播放器（iOS 27 实测）按下加粗 2pt 不回弹，松手恢复时带一点回弹。
        .animation(
            isDragging
                ? .spring(response: 0.37, dampingFraction: 0.78)
                : .spring(response: 0.397, dampingFraction: 0.632),
            value: isDragging
        )
        .opacity(model.canSeek ? 1 : 0.5)
        .disabled(!model.canSeek)
        // 系统手势或来电打断时 onEnded 不会来，按最后看到的位置提交，和松手一样。
        .onChange(of: isDragging) { _, dragging in
            if !dragging, dragStartTime != nil { endDrag() }
        }
        .accessibilityElement()
        .accessibilityLabel("Playback Position")
        .accessibilityValue(
            Text(verbatim: HUDFormat.spokenPosition(current: model.currentTime, duration: model.duration))
        )
        // VoiceOver 上下轻扫不走拖动状态机，按跳转按钮的步长跳。
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: skip(.forward)
            case .decrement: skip(.backward)
            @unknown default: break
            }
        }
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isDragging) { _, dragging, _ in dragging = true }
            .onChanged { value in
                let start = dragStartTime ?? beginDrag()
                guard width > 0 else { return }
                let offset = Double(value.translation.width / width) * model.duration
                let target = min(max(start + offset, 0), model.duration)
                // 拖过两端后把起点挪过来，手指一回头进度就跟着走，不用先退回多拖的那段。
                if target != start + offset { dragStartTime = target - offset }
                model.scrubChanged(to: target)
            }
            .onEnded { _ in endDrag() }
    }

    private func beginDrag() -> Double {
        model.scrubBegan()
        dragStartTime = model.currentTime
        return model.currentTime
    }

    private func endDrag() {
        dragStartTime = nil
        model.scrubEnded(commit: true)
    }

    private func skip(_ direction: PlayerModel.SkipDirection) {
        model.skip(direction, seconds: PlayerTransportRow.skipSeconds, accumulatedTotal: nil)
    }
}
