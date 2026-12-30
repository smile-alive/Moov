import AetherEngine
import SwiftUI

struct PlayerView: View {
    @State private var model: PlayerModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.isRegularLayout) private var isRegularLayout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var departedOrientation: UIInterfaceOrientation?

    private var fold: FoldLayout { model.foldLayout ?? .flat }

    private var ignoresOrientationLock: Bool { PlayerOrientation.ignoresRequests(isRegularLayout: isRegularLayout) }

    init(engine: AetherEngine, file: VideoFile, store: PlaybackStore) {
        _model = State(initialValue: PlayerModel(engine: engine, file: file, store: store))
    }

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()
            // 放大后的画面放在 overlay 里，超出容器的部分不会撑大播放页的布局。
            // 画面按真实尺寸放大而不是 scaleEffect，视频图层才会按放大后的分辨率渲染。
            Color.clear
                .overlay {
                    AetherPlayerSurface(engine: model.engine)
                        .frame(
                            width: model.containerSize.width * model.zoomScale,
                            height: model.containerSize.height * model.zoomScale
                        )
                        .offset(model.zoomOffset)
                }
                .onGeometryChange(for: CGSize.self, of: \.size) { old, new in
                    model.containerResized(from: old, to: new)
                }
                .clipped()
                .ignoresSafeArea()
                .padding(fold.video)
            SubtitleOverlay(model: model)
                .padding(fold.video)
            PlayerGestureOverlay(model: model)
                .ignoresSafeArea()
                .sensoryFeedback(.impact(weight: .light), trigger: model.isSpeedBoosted) { _, boosted in boosted }
                .sensoryFeedback(.impact(weight: .light), trigger: model.boundaryBumps)
                // VoiceOver 会接管点击，手势层需提供等效的激活动作。
                .accessibilityElement()
                .accessibilityLabel(Text(verbatim: model.file.name))
                .accessibilityHint(
                    model.isLocked
                        ? Text("Locked. Double-tap to show the Unlock button.")
                        : Text("Shows or hides the playback controls.")
                )
                .accessibilityAction { model.handleSingleTap() }
                .accessibilityActions {
                    if model.isLocked { Button("Unlock", action: model.unlock) }
                }
            PlayerHUDLayer(model: model)
                .padding(fold.hud)
                .fillsVerticalBarArea()
            PlayerControlsLayer(model: model, onClose: close)
                .fillsVerticalBarArea()
            PlayerStatusLayer(model: model, onClose: close)
                .padding(fold.hud)
                .fillsVerticalBarArea()
        }
        .focusedSceneValue(\.playerCommandTarget, PlayerCommandTarget(model: model, close: close))
        // 只调整各层边距，不切换视图结构，开合时播放画面不会重建。
        .background {
            // 折痕位置要和铺满全宽的控件用同一个坐标系。
            Color.clear
                .onGeometryChange(for: FoldLayout?.self) { proxy in
                    if #available(iOS 27.1, *) { FoldLayout.make(proxy) } else { nil }
                } action: {
                    model.foldLayout = $0
                }
                .fillsVerticalBarArea()
        }
        .animation(reduceMotion ? nil : .smooth, value: model.foldLayout)
        // 把动作挂在共同祖先上，焦点落在任一控件时都能触发。
        .accessibilityAction(.magicTap) { model.togglePlayPause() }
        .accessibilityAction(.escape, close)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .statusBarHidden(!PlayerTopBar.keepsStatusBar)
        // iPad 的窗口控制按钮也由它控制显隐。
        .persistentSystemOverlays(
            PlayerTopBar.keepsStatusBar && model.controlsVisible && !model.isLocked ? .automatic : .hidden
        )
        // 隐藏返回按钮也会禁用侧滑返回。
        .navigationBarBackButtonHidden(model.isLocked)
        .onAppear(perform: rotateAsRemembered)
        .task { await model.start() }
        .onDisappear {
            model.close()
            if ignoresOrientationLock { PlayerOrientation.release() } else { PlayerOrientation.followDevice() }
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            model.scenePhaseChanged(newPhase)
            trackOrientation(from: oldPhase, to: newPhase)
        }
        .onChange(of: model.isLocked) { _, locked in
            if locked && !ignoresOrientationLock {
                PlayerOrientation.lockToCurrent()
            } else {
                PlayerOrientation.unlock()
            }
        }
        // 展开到内屏要解除锁定或旋转按钮留下的方向限制，锁定时合上回到外屏再按当前方向锁定。
        .onChange(of: ignoresOrientationLock) { _, ignores in
            if ignores {
                PlayerOrientation.release()
            } else if model.isLocked {
                PlayerOrientation.lockToCurrent()
            }
        }
        .onChange(of: voiceOverEnabled, initial: true) { _, enabled in
            if enabled { model.showControls() } else { model.voiceOverEnded() }
        }
    }

    private func close() {
        dismiss()
    }

    /// 已经横屏时不再请求，否则手机转回竖直后界面不会跟着转。
    private func rotateAsRemembered() {
        guard PlayerSettings.opensInLandscape(), !ignoresOrientationLock,
            PlayerOrientation.interfaceOrientation?.isLandscape != true
        else { return }
        PlayerOrientation.rotate(toLandscape: true)
    }

    /// 离开前台时记下方向，回来后恢复。回到前台也会经过 `inactive`，此时系统可能已重设方向。
    private func trackOrientation(from oldPhase: ScenePhase, to newPhase: ScenePhase) {
        if oldPhase == .active {
            departedOrientation = PlayerOrientation.interfaceOrientation
        } else if newPhase == .active, let departed = departedOrientation {
            departedOrientation = nil
            if !ignoresOrientationLock { PlayerOrientation.restore(departed) }
        }
    }
}
