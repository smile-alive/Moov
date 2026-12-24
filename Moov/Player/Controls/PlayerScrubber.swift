import SwiftUI

/// iOS 26 的无滑块 Slider 在快速拖动后仍有惯性，轻扫还可能漏掉编辑开始回调。
struct PlayerScrubber: View {
    let model: PlayerModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var dragStartTime: Double?
    @GestureState private var isDragging = false

    private var upperBound: Double { max(model.duration, 1) }

    var body: some View {
        Group {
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
        // iPhone Duo 外屏横过来时，摄像头可能在右下角。
        .containerCornerOffset(.horizontal, sizeToFit: true)
    }

    // 预留最长时间文本的宽度，防止时间位数变化时进度条伸缩。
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
            // 平移再裁剪，进度接近零时也能保留圆头。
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
        .animation(
            isDragging
                ? .spring(response: 0.37, dampingFraction: 0.78)
                : .spring(response: 0.397, dampingFraction: 0.632),
            value: isDragging
        )
        .opacity(model.canSeek ? 1 : 0.5)
        .disabled(!model.canSeek)
        // 系统手势或来电可能中断拖动，导致 `onEnded` 不触发。
        .onChange(of: isDragging) { _, dragging in
            if !dragging, dragStartTime != nil { endDrag() }
        }
        .accessibilityElement()
        .accessibilityLabel("Playback Position")
        .accessibilityValue(
            Text(verbatim: HUDFormat.spokenPosition(current: model.currentTime, duration: model.duration))
        )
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
                // 越过端点后重设起点，手指反向移动时进度才会立即跟随。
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
