import SwiftUI

struct PlayerControlsLayer: View {
    let model: PlayerModel
    let onClose: () -> Void

    /// 隐藏状态栏后，横屏和 iPhone Duo 内屏的顶部安全区可能为零，控件至少要离顶边这么远。
    private static let minimumTopGap: CGFloat = 20
    private static let snapshotGap: CGFloat = 12
    /// 图标按钮和时钟继续放大会互相压住、撑出圆圈，还会遮挡更多字幕。文件名、进度时间和面板不限制。
    static let typeSizes = ...DynamicTypeSize.xxxLarge

    static func topPadding(safeAreaTop: CGFloat) -> CGFloat { max(0, minimumTopGap - safeAreaTop) }

    @State private var safeAreaTop: CGFloat = 0
    @State private var windowControlsHeight: CGFloat?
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

    /// 控件区较窄时，音量条和快进提示会压到截图按钮。
    private var snapshotShown: Bool {
        guard !model.hasWideControls else { return othersShown }
        return switch model.hud {
        case .volume, .skip(.forward, _): false
        default: othersShown
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom)
                .frame(height: model.bottomControlsHeight + 90)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea()
                // 桌面姿态下控件区不压在画面上，不需要压暗。
                .opacity(chromeShown && model.foldLayout?.isTabletop != true ? 1 : 0)
                .allowsHitTesting(false)
            // 只挪控件，渐变仍铺满全宽，书本姿态下才不会在折痕处截出一道边。
            ZStack {
                controls
                if model.isLocked && model.unlockHintVisible {
                    Button("Unlock", systemImage: "lock.fill", action: model.unlock)
                        .buttonStyle(.glass)
                        .controlSize(.large)
                }
            }
            .padding(model.foldLayout?.controls ?? EdgeInsets())
        }
        .environment(\.colorScheme, .dark)
        .animation(.linear(duration: 0.15), value: chromeShown)
        .animation(.linear(duration: 0.15), value: othersShown)
        .animation(.linear(duration: 0.15), value: snapshotShown)
        .animation(.linear(duration: 0.15), value: model.unlockHintVisible)
        .onDisappear {
            if model.isScrubbing { model.scrubEnded(commit: false) }
        }
    }

    private var controls: some View {
        VStack(spacing: 0) {
            PlayerTopBar(model: model, windowControlsHeight: windowControlsHeight, onClose: onClose)
                .dynamicTypeSize(Self.typeSizes)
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
        .onGeometryChange(for: CGFloat.self) {
            $0.safeAreaInsets.top
        } action: {
            safeAreaTop = $0
        }
        .padding(.horizontal)
        .padding(.top, windowControlsHeight == nil ? Self.topPadding(safeAreaTop: safeAreaTop) : 0)
        .onGeometryChange(for: CGFloat?.self) { [keepsStatusBar = PlayerTopBar.keepsStatusBar] proxy in
            // 顶角的值含圆角，左上比右上高才说明有窗口控制按钮。Duo 两角的圆角本就不同，要排除。
            let corners = proxy.containerCornerInsets
            guard keepsStatusBar, corners.topLeading.height > corners.topTrailing.height else { return nil }
            return corners.topLeading.height - proxy.safeAreaInsets.top
        } action: {
            windowControlsHeight = $0
        }
        .overlay {
            PlayerTransportRow(model: model)
                .dynamicTypeSize(Self.typeSizes)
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
            let hasWideControls = model.hasWideControls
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
            .dynamicTypeSize(Self.typeSizes)
            // 控件区较窄时中间一行几乎占满宽度，截图按钮的底边放到那一行上方。
            .alignmentGuide(VerticalAlignment.center) { button in
                hasWideControls ? button[VerticalAlignment.center] : button.height + lift
            }
            .padding(.horizontal)
            .opacity(snapshotShown ? 1 : 0)
            .allowsHitTesting(snapshotShown)
        }
        .opacity(chromeShown ? 1 : 0)
        .allowsHitTesting(chromeShown)
    }
}
