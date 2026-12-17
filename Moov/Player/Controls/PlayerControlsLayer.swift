import SwiftUI

struct PlayerControlsLayer: View {
    let model: PlayerModel
    let onClose: () -> Void
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// 隐藏状态栏后，横屏顶部的安全区边距为零。
    static let landscapeTopInset: CGFloat = 20
    private static let snapshotGap: CGFloat = 12

    @State private var transportHeight: CGFloat = 0

    init(model: PlayerModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    private var chromeShown: Bool {
        if case .failed = model.phase { return false }
        return model.controlsVisible && !model.isLocked
    }

    private var othersShown: Bool { !model.isScrubbing }

    var body: some View {
        ZStack {
            LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom)
                .frame(height: model.bottomControlsHeight + 90)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea()
                .opacity(chromeShown ? 1 : 0)
                .allowsHitTesting(false)
            VStack(spacing: 0) {
                PlayerTopBar(model: model, onClose: onClose)
                    .opacity(othersShown ? 1 : 0)
                    .allowsHitTesting(othersShown)
                    // 顶部浮层在控件显示时要让到顶栏下方。
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        model.topControlsHeight = $0
                    }
                Spacer()
                VStack(spacing: 0) {
                    PlayerBottomBar(model: model)
                    PlayerScrubber(model: model)
                }
                // 控件隐藏时仍要测量高度，字幕才能在控件出现时立即让位。
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    model.bottomControlsHeight = $0
                }
            }
            .padding(.horizontal)
            .padding(.top, verticalSizeClass == .compact ? Self.landscapeTopInset : 0)
            .overlay {
                PlayerTransportRow(model: model)
                    .opacity(othersShown ? 1 : 0)
                    .allowsHitTesting(othersShown)
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        transportHeight = $0
                    }
            }
            .overlay(alignment: .trailing) {
                // 对齐闭包是 Sendable，先取出当前值。
                let isLandscape = verticalSizeClass == .compact
                let lift = transportHeight / 2 + Self.snapshotGap
                Button(action: model.saveSnapshot) {
                    Label("Save Screenshot", systemImage: "camera")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 30, minHeight: 30)
                }
                .font(.title3.weight(.medium))
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .disabled(model.phase != .ready || model.isSavingSnapshot)
                // 竖屏时中间一行几乎占满宽度，截图按钮的底边放到那一行上方。
                .alignmentGuide(VerticalAlignment.center) { button in
                    isLandscape ? button[VerticalAlignment.center] : button.height + lift
                }
                .padding(.horizontal)
                .opacity(othersShown ? 1 : 0)
                .allowsHitTesting(othersShown)
            }
            .opacity(chromeShown ? 1 : 0)
            .allowsHitTesting(chromeShown)

            if model.isLocked && model.unlockHintVisible {
                Button("Unlock", systemImage: "lock.fill", action: model.unlock)
                    .buttonStyle(.glass)
                    .controlSize(.large)
            }
        }
        .environment(\.colorScheme, .dark)
        .animation(.linear(duration: 0.15), value: chromeShown)
        .animation(.linear(duration: 0.15), value: othersShown)
        .animation(.linear(duration: 0.15), value: model.unlockHintVisible)
        .onDisappear {
            if model.isScrubbing { model.scrubEnded(commit: false) }
        }
    }
}
