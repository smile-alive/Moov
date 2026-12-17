import SwiftUI

struct PlayerHUDLayer: View {
    let model: PlayerModel
    @State private var loader: ScrubPreviewLoader
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let portraitSkipLift: CGFloat = 64
    private static let topBarGap: CGFloat = 12

    init(model: PlayerModel) {
        self.model = model
        _loader = State(initialValue: ScrubPreviewLoader(engine: model.engine, url: model.file.url))
    }

    var body: some View {
        ZStack {
            if let hud = model.hud {
                content(for: hud)
                    .transition(springsIn ? .scale(scale: 0.8).combined(with: .opacity) : .opacity)
            }
            // 松手后预览仍在淡出，底部进度条不能跟着重新出现。
            if case .seek = model.hud, model.isScrubbing, !model.controlsVisible {
                bottomProgress
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(springsIn ? .spring(response: 0.35, dampingFraction: 0.7) : .easeInOut(duration: 0.2), value: kind)
        .allowsHitTesting(false)
        .onChange(of: model.hud) { old, new in
            if case .seek(let target, _) = new {
                loader.request(at: target)
            } else if case .seek = old {
                loader.end()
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
            levelHUD(level, edge: .trailing) {
                Image(systemName: HUDFormat.volumeSymbol(level), variableValue: level)
                    .symbolVariableValueMode(.draw)
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel("Volume \(HUDFormat.percent(level))%")
        case .brightness(let level):
            levelHUD(level, edge: .leading) {
                SunGlyph(level: level)
            }
            .accessibilityLabel("Brightness \(HUDFormat.percent(level))%")
        case .skip(let direction, let total):
            let capsule = Label(
                HUDFormat.skipText(direction, totalSeconds: total),
                systemImage: direction == .backward ? "backward.fill" : "forward.fill"
            )
            .font(.headline)
            .monospacedDigit()
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            // 按钮所在列可能容不下完整的提示文字。
            .fixedSize()
            Group {
                if verticalSizeClass == .regular {
                    // 竖屏时按跳转按钮的位置对齐，三等分会使提示贴近屏幕边缘。
                    HStack(spacing: 40) {
                        skipColumn(direction == .backward) { capsule }.frame(width: 50)
                        Color.clear.frame(width: 54)
                        skipColumn(direction == .forward) { capsule }.frame(width: 50)
                    }
                    .offset(y: -Self.portraitSkipLift)
                } else {
                    HStack(spacing: 0) {
                        skipColumn(direction == .backward) { capsule }
                        Color.clear.frame(maxWidth: .infinity)
                        skipColumn(direction == .forward) { capsule }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                direction == .backward ? Text("Back \(total) seconds") : Text("Forward \(total) seconds"))
        case .seek(let target, let delta):
            seekCard(target: target, delta: delta)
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

    private func zoomSymbol(_ mode: PlayerModel.PictureMode, scale: CGFloat) -> String {
        switch mode {
        case .fit: "arrow.down.right.and.arrow.up.left"
        case .fill: "arrow.up.left.and.arrow.down.right"
        case .custom: scale < ZoomPolicy.fitScale ? "minus.magnifyingglass" : "plus.magnifyingglass"
        }
    }

    private func skipColumn<Content: View>(_ active: Bool, @ViewBuilder _ content: () -> Content) -> some View {
        Group {
            if active { content() } else { Color.clear }
        }
        .frame(maxWidth: .infinity)
    }

    private func topCapsule<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .font(.headline)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .padding(.top, verticalSizeClass == .compact ? PlayerControlsLayer.landscapeTopInset : 0)
            // 竖屏时顶栏两组按钮之间放不下浮层，控件显示时移到顶栏下方。
            .padding(.top, model.controlsVisible && !model.isLocked ? model.topControlsHeight + Self.topBarGap : 0)
            .animation(.easeInOut(duration: 0.2), value: model.controlsVisible)
            .frame(maxHeight: .infinity, alignment: .top)
            .accessibilityElement(children: .ignore)
    }

    @ViewBuilder
    private func levelHUD(
        _ level: Double, edge: HorizontalEdge, @ViewBuilder icon: () -> some View
    ) -> some View {
        let icon = levelIcon(icon())
        let clamped = min(max(level, 0), 1)
        if verticalSizeClass == .regular {
            VStack(spacing: 12) {
                Capsule()
                    .fill(.white.opacity(0.25))
                    .frame(width: 6, height: 140)
                    .overlay(alignment: .bottom) {
                        Capsule().fill(.tint).frame(height: 140 * clamped)
                    }
                icon
            }
            .font(.headline)
            .padding(.vertical, 16)
            .padding(.horizontal, 12)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal)
            .frame(maxWidth: .infinity, alignment: edge == .leading ? .leading : .trailing)
            .accessibilityElement(children: .ignore)
        } else {
            topCapsule {
                HStack(spacing: 10) {
                    icon
                    ProgressView(value: clamped)
                        .frame(width: 120)
                }
            }
        }
    }

    private func levelIcon(_ glyph: some View) -> some View {
        ZStack {
            Image(systemName: "speaker.wave.3.fill").hidden()
            Image(systemName: "sun.max.fill").hidden()
        }
        .overlay { glyph }
    }

    private func seekCard(target: Double, delta: Double) -> some View {
        VStack(spacing: 10) {
            if loader.isAvailable {
                Color.black.opacity(0.25)
                    .frame(width: previewFrameSize.width, height: previewFrameSize.height)
                    .overlay {
                        if let image = loader.image {
                            Image(decorative: image, scale: 1)
                                .resizable()
                                .scaledToFill()
                        }
                    }
                    .clipShape(.rect(cornerRadius: 8))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.9), lineWidth: 1.5)
                    }
            }
            HStack(spacing: 0) {
                Text(TimeFormat.clock(target))
                Text(verbatim: " / \(TimeFormat.clock(model.duration))")
                    .foregroundStyle(.white.opacity(0.7))
            }
            .font(.title3.bold())
            .monospacedDigit()
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.5), radius: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Seek to \(TimeFormat.clock(target))")
        .accessibilityValue(HUDFormat.seekDetail(delta: delta, duration: model.duration))
    }

    private var previewFrameSize: CGSize {
        let box = ScrubPreviewLoader.previewSize
        guard let aspect = model.videoAspect, aspect > 0 else { return box }
        return aspect > box.width / box.height
            ? CGSize(width: box.width, height: (box.width / aspect).rounded())
            : CGSize(width: (box.height * aspect).rounded(), height: box.height)
    }

    private var bottomProgress: some View {
        ProgressView(
            value: min(max(model.currentTime, 0), max(model.duration, 1)),
            total: max(model.duration, 1)
        )
        .tint(.white)
        .padding(.horizontal)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
