import AetherEngine
import SwiftUI

struct PlayerView: View {
    @State private var model: PlayerModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    /// 离开前台时的界面方向，回到前台后转回去。
    @State private var departedOrientation: UIInterfaceOrientation?

    init(engine: AetherEngine, file: VideoFile, store: PlaybackStore) {
        _model = State(initialValue: PlayerModel(engine: engine, file: file, store: store))
    }

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()
            GeometryReader { proxy in
                // 缩放在宿主侧完成，surface 放大布局并居中，engine 保持 aspect-fit。
                AetherPlayerSurface(engine: model.engine)
                    .frame(width: proxy.size.width * model.zoomScale, height: proxy.size.height * model.zoomScale)
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                    .onChange(of: proxy.size, initial: true) { old, new in model.containerResized(from: old, to: new) }
            }
            .clipped()
            .ignoresSafeArea()
            SubtitleOverlay(model: model)
            PlayerGestureOverlay(model: model)
                .ignoresSafeArea()
                .sensoryFeedback(.impact(weight: .light), trigger: model.isSpeedBoosted) { _, boosted in boosted }
                .sensoryFeedback(.impact(weight: .light), trigger: model.boundaryBumps)
                // VoiceOver 下 UIKit 手势收不到点击，整个手势层是一个元素，激活等于单击（显示或隐藏控件）。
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
            PlayerControlsLayer(model: model, onClose: close)
            PlayerStatusLayer(model: model, onClose: close)
        }
        // 这两个动作从焦点元素沿祖先往上找，挂在最外层，焦点在控件上时也能收到。
        .accessibilityAction(.magicTap) { model.togglePlayPause() }
        .accessibilityAction(.escape, close)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        // 锁定后，第一次边缘滑动只显示系统提示，不会退出页面。
        .defersSystemGestures(on: model.isLocked ? .all : [])
        // 隐藏返回按钮会连带关掉交互式返回，锁定时误触左边缘右滑不会退出播放页。
        .navigationBarBackButtonHidden(model.isLocked)
        .sheet(item: $model.presentedPanel) { panel in
            Group {
                switch panel {
                case .subtitles: SubtitlePanel(model: model)
                case .audio: AudioTrackPanel(model: model)
                }
            }
            // 背后的页面始终是深色，亮色 sheet 盖在上面在暗处会刺眼。
            .preferredColorScheme(.dark)
            .presentationDetents([.medium, .large])
            .presentationCompactAdaptation(horizontal: .sheet, vertical: .sheet)
        }
        .task { await model.start() }
        .onDisappear {
            model.close()
            PlayerOrientation.followDevice()
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            model.scenePhaseChanged(newPhase)
            // 只在刚离开 active 时记方向，因为从后台回来途中的 inactive 已经是系统给的方向。
            // 宽高比还没到就不记，因为首次转屏在离开期间才请求，回来再恢复会把它盖掉。
            // shortcut: 宽高比已到但首次转屏还在重试（约 1.5 秒内）时离开，回来仍会恢复成转屏前的方向；
            // 要补就得让 PlayerOrientation 记住转屏是否完成，等真机上确实撞到再做。
            if oldPhase == .active, model.videoAspect != nil {
                departedOrientation = PlayerOrientation.interfaceOrientation
            } else if newPhase == .active, let departed = departedOrientation {
                departedOrientation = nil
                PlayerOrientation.restore(departed)
            }
        }
        // 锁定除了防误触，也把界面固定在锁定时的方向。
        .onChange(of: model.isLocked) { _, locked in
            if locked { PlayerOrientation.lockToCurrent() } else { PlayerOrientation.unlock() }
        }
        // 隐藏的控件不在无障碍树里；VoiceOver 开着时控件一直显示，自动隐藏也会跳过。
        // 关掉 VoiceOver 后没有别的路径重新排自动隐藏，这里重新开始计时。
        .onChange(of: voiceOverEnabled, initial: true) { _, enabled in
            if enabled { model.showControls() } else { model.voiceOverEnded() }
        }
        // 每个页面只触发一次，因为 videoAspect 在首次加载后从 nil 变为文件宽高比，之后不会变回 nil。
        .onChange(of: model.videoAspect) { _, aspect in
            if let aspect { PlayerOrientation.request(forAspect: aspect) }
        }
    }

    /// 退出只有离开页面这一条路，之后由 `onDisappear` 关闭 model。
    private func close() {
        dismiss()
    }
}
