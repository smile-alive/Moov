import AetherEngine
import SwiftUI

struct PlayerView: View {
    @State private var model: PlayerModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @State private var departedOrientation: UIInterfaceOrientation?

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
            SubtitleOverlay(model: model)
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
            PlayerControlsLayer(model: model, onClose: close)
            PlayerStatusLayer(model: model, onClose: close)
        }
        // 把动作挂在共同祖先上，焦点落在任一控件时都能触发。
        .accessibilityAction(.magicTap) { model.togglePlayPause() }
        .accessibilityAction(.escape, close)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        // 隐藏返回按钮也会禁用侧滑返回。
        .navigationBarBackButtonHidden(model.isLocked)
        .sheet(item: $model.presentedPanel) { panel in
            Group {
                switch panel {
                case .subtitles: SubtitlePanel(model: model)
                case .audio: AudioTrackPanel(model: model)
                }
            }
            .preferredColorScheme(.dark)
            .presentationDetents([.medium, .large])
            .scrollContentBackground(.hidden)
            .presentationBackground { Color.clear.glassEffect(.regular, in: ConcentricRectangle()) }
            .presentationCompactAdaptation(horizontal: .sheet, vertical: .sheet)
        }
        .task { await model.start() }
        .onDisappear {
            model.close()
            PlayerOrientation.followDevice()
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            model.scenePhaseChanged(newPhase)
            trackOrientation(from: oldPhase, to: newPhase)
        }
        .onChange(of: model.isLocked) { _, locked in
            if locked { PlayerOrientation.lockToCurrent() } else { PlayerOrientation.unlock() }
        }
        .onChange(of: voiceOverEnabled, initial: true) { _, enabled in
            if enabled { model.showControls() } else { model.voiceOverEnded() }
        }
    }

    private func close() {
        dismiss()
    }

    /// 离开前台时记下方向，回来后恢复。回到前台也会经过 `inactive`，此时系统可能已重设方向。
    private func trackOrientation(from oldPhase: ScenePhase, to newPhase: ScenePhase) {
        if oldPhase == .active {
            departedOrientation = PlayerOrientation.interfaceOrientation
        } else if newPhase == .active, let departed = departedOrientation {
            departedOrientation = nil
            PlayerOrientation.restore(departed)
        }
    }
}
