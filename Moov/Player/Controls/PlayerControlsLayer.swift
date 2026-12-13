import SwiftUI

/// 隐藏的控件和空白区域不接收触摸，下层的手势 overlay 才能始终收到。
struct PlayerControlsLayer: View {
    let model: PlayerModel
    let onClose: () -> Void
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// 状态栏隐藏后横屏没有顶部 safe-area inset，top bar 和顶部 HUD 都按它离开屏幕边缘。
    static let landscapeTopInset: CGFloat = 20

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
            // 文件名、时间和进度条没有玻璃底，靠这层渐变保证在亮画面上可读。
            // 盖住整个底部控件组再往上过渡一段，字号变大时跟着变高。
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
                Spacer()
                VStack(spacing: 0) {
                    PlayerBottomBar(model: model)
                    PlayerScrubber(model: model)
                }
                // 隐藏时也照常布局，所以控件出现前高度就已就绪；Dynamic Type 变化时跟着更新。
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
        // 系统播放器（iOS 27 实测）控件显隐是 0.15s 线性淡入淡出，拖进度条时其余控件同样淡出。
        .animation(.linear(duration: 0.15), value: chromeShown)
        .animation(.linear(duration: 0.15), value: othersShown)
        .animation(.linear(duration: 0.15), value: model.unlockHintVisible)
        // slider 交互被取消（系统手势、来电、view 销毁）时，不能让 scrub 一直处于打开状态。
        .onDisappear {
            if model.isScrubbing { model.scrubEnded(commit: false) }
        }
    }
}
