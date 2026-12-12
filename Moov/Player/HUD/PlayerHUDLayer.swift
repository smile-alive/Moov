import SwiftUI

struct PlayerHUDLayer: View {
    let model: PlayerModel
    @State private var loader: ScrubPreviewLoader
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// 竖屏时快进提示会和跳转按钮叠在一起，上移到按钮行上方。
    private static let portraitSkipLift: CGFloat = 64

    init(model: PlayerModel) {
        self.model = model
        _loader = State(initialValue: ScrubPreviewLoader(engine: model.engine, url: model.file.url))
    }

    var body: some View {
        ZStack {
            if let hud = model.hud {
                content(for: hud)
                    .transition(.opacity)
            }
            // 只在拖动进行中显示；松手后 seek 浮层还要淡出 0.5 秒，这时控件恰好隐藏会闪出这条线。
            if case .seek = model.hud, model.isScrubbing, !model.controlsVisible {
                bottomProgress
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 只用 opacity 动画，Reduce Motion 就不需要单独处理。
        .animation(.easeInOut(duration: 0.2), value: kind)
        .allowsHitTesting(false)
        .onChange(of: model.hud) { old, new in
            if case .seek(let target, _) = new {
                loader.request(at: target)
            } else if case .seek = old {
                loader.end()
            }
        }
    }

    /// 只标识 HUD 是哪一种，同一个 HUD 内的数值变化不会重新触发淡入淡出。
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
                    Image(systemName: "forward.fill")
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
            // 竖屏列只有按钮宽，不按理想尺寸排会把文字截断。
            .fixedSize()
            Group {
                if verticalSizeClass == .regular {
                    // 三等分列在竖屏会让提示贴边，改为对准跳转按钮，尺寸同 PlayerTransportRow。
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
            // 已经本地化；倍数是数字，不翻译。
            let label = HUDFormat.zoomLabel(mode, scale: scale)
            topCapsule {
                Label {
                    Text(verbatim: label)
                } icon: {
                    Image(systemName: zoomSymbol(mode))
                }
            }
            .accessibilityLabel(Text(verbatim: label))
        }
    }

    private func zoomSymbol(_ mode: PlayerModel.PictureMode) -> String {
        switch mode {
        case .fit: "arrow.down.right.and.arrow.up.left"
        case .fill: "arrow.up.left.and.arrow.down.right"
        case .custom: "plus.magnifyingglass"
        }
    }

    /// 三等分列之一；只有被点击的那一列放 capsule，这样它正好居中在那一份里。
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
                // 固定占位，帧还在加载或没有帧时，尺寸不变。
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
        // 没有玻璃底，亮画面上靠阴影保证可读。
        .shadow(color: .black.opacity(0.5), radius: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Seek to \(TimeFormat.clock(target))")
        .accessibilityValue(HUDFormat.seekDetail(delta: delta, duration: model.duration))
    }

    /// 按视频宽高比放进 `previewSize`，宽银幕和竖屏视频的帧都不留空。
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
