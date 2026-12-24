import SwiftUI

struct PlayerHUDLayer: View {
    let model: PlayerModel
    // 创建 FrameExtractor 有开销，只在首次出现时建一次，不随视图 init 重复创建。
    @State private var loader: ScrubPreviewLoader?
    @State private var safeAreaTop: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let topBarGap: CGFloat = 12

    var body: some View {
        ZStack {
            if let hud = model.hud {
                content(for: hud)
                    .transition(springsIn ? .scale(scale: 0.8).combined(with: .opacity) : .opacity)
            }
            // 松手后预览仍在淡出，底部进度条不能跟着重新出现。
            if case .seek = model.hud, model.isScrubbing, !model.controlsVisible {
                BottomProgressBar(currentTime: model.currentTime, duration: model.duration)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self) {
            $0.safeAreaInsets.top
        } action: {
            safeAreaTop = $0
        }
        .animation(springsIn ? .spring(response: 0.35, dampingFraction: 0.7) : .easeInOut(duration: 0.2), value: kind)
        .allowsHitTesting(false)
        .task {
            loader = ScrubPreviewLoader(engine: model.engine, url: model.file.url)
        }
        .onChange(of: model.hud) { old, new in
            if case .seek(let target, _) = new {
                loader?.request(at: target)
            } else if case .seek = old {
                loader?.end()
            }
        }
    }

    /// 倍速提示用弹簧弹出，其余提示和减弱动态效果时只淡入淡出。
    private var springsIn: Bool { model.hud == .speed && !reduceMotion }

    /// 只在提示类型变化时播放动画，数值更新不触发淡入淡出。
    private var kind: Int {
        switch model.hud {
        case nil: 0
        case .speed: 1
        case .volume: 2
        case .brightness: 3
        case .skip(let direction, _): direction == .backward ? 4 : 5
        case .seek: 6
        case .playPause: 7
        case .zoom: 8
        case .snapshot: 9
        }
    }

    private var topInset: CGFloat { PlayerControlsLayer.topPadding(safeAreaTop: safeAreaTop) }

    private var topClearance: CGFloat {
        model.controlsVisible && !model.isLocked ? model.topControlsHeight + Self.topBarGap : 0
    }

    @ViewBuilder
    private func content(for hud: PlayerModel.HUD) -> some View {
        switch hud {
        case .speed:
            topCapsule {
                Label {
                    Text(verbatim: "2×")
                } icon: {
                    ForwardConveyor()
                }
            }
            .accessibilityLabel("Playing at 2× speed")
        case .volume(let level):
            LevelHUD(
                level: level, edge: .trailing, isLandscape: model.isLandscape, topInset: topInset,
                topClearance: topClearance, controlsVisible: model.controlsVisible
            ) {
                Image(systemName: HUDFormat.volumeSymbol(level), variableValue: level)
                    .symbolVariableValueMode(.draw)
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel("Volume \(HUDFormat.percent(level))%")
        case .brightness(let level):
            LevelHUD(
                level: level, edge: .leading, isLandscape: model.isLandscape, topInset: topInset,
                topClearance: topClearance, controlsVisible: model.controlsVisible
            ) {
                SunGlyph(level: level)
            }
            .accessibilityLabel("Brightness \(HUDFormat.percent(level))%")
        case .skip(let direction, let total):
            SkipHUD(direction: direction, total: total, hasWideControls: model.hasWideControls)
                .dynamicTypeSize(PlayerControlsLayer.typeSizes)
        case .seek(let target, let delta):
            // 竖屏或控件显示时，居中会让时间压住字幕，改为放在上半屏的底部。
            let isCentered = model.isLandscape && !model.controlsVisible
            VStack(spacing: 0) {
                SeekHUD(
                    target: target, delta: delta, duration: model.duration,
                    videoAspect: model.videoAspect, loader: loader
                )
                .frame(maxHeight: .infinity, alignment: isCentered ? .center : .bottom)
                if !isCentered { Color.clear }
            }
        case .playPause(let isPlaying):
            Image(systemName: isPlaying ? "play.fill" : "pause.fill")
                .font(.title)
                .frame(width: 64, height: 64)
                .glassEffect(.regular, in: .circle)
                .accessibilityLabel(isPlaying ? Text("Play") : Text("Pause"))
        case .zoom(let mode, let scale):
            let label = HUDFormat.zoomLabel(mode, scale: scale)
            topCapsule {
                Label {
                    Text(verbatim: label)
                } icon: {
                    Image(systemName: zoomSymbol(mode, scale: scale))
                }
            }
            .accessibilityLabel(Text(verbatim: label))
        case .snapshot(let image):
            topCapsule {
                if let image {
                    Label {
                        Text("Saved to Photos")
                    } icon: {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .scaledToFit()
                            .frame(height: 24)
                            .clipShape(.rect(cornerRadius: 4))
                    }
                } else {
                    Label("Couldn't Save Screenshot", systemImage: "exclamationmark.triangle.fill")
                }
            }
            .accessibilityLabel(image == nil ? Text("Couldn't Save Screenshot") : Text("Saved to Photos"))
        }
    }

    private func topCapsule<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        TopCapsule(topInset: topInset, topClearance: topClearance, controlsVisible: model.controlsVisible) {
            content()
        }
    }

    private func zoomSymbol(_ mode: PlayerModel.PictureMode, scale: CGFloat) -> String {
        switch mode {
        case .fit: "arrow.down.right.and.arrow.up.left"
        case .fill: "arrow.up.left.and.arrow.down.right"
        case .custom: scale < ZoomPolicy.fitScale ? "minus.magnifyingglass" : "plus.magnifyingglass"
        }
    }
}
