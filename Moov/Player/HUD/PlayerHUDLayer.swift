import SwiftUI

struct PlayerHUDLayer: View {
    let model: PlayerModel
    @State private var loader: ScrubPreviewLoader
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    init(model: PlayerModel) {
        self.model = model
        _loader = State(initialValue: ScrubPreviewLoader(engine: model.engine))
    }

    var body: some View {
        ZStack {
            if let hud = model.hud {
                content(for: hud)
                    .transition(.opacity)
            }
            if case .seek = model.hud, !model.controlsVisible {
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
            topCapsule { levelLabel(HUDFormat.volumeSymbol(level), level, variable: true) }
                .accessibilityLabel("Volume \(HUDFormat.percent(level))%")
        case .brightness(let level):
            topCapsule { levelLabel("sun.max.fill", level, variable: false) }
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
            HStack(spacing: 0) {
                skipColumn(direction == .backward) { capsule }
                Color.clear.frame(maxWidth: .infinity)
                skipColumn(direction == .forward) { capsule }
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

    private func levelLabel(_ symbol: String, _ level: Double, variable: Bool) -> some View {
        HStack(spacing: 10) {
            if variable {
                Image(systemName: symbol, variableValue: level)
            } else {
                Image(systemName: symbol)
            }
            ProgressView(value: min(max(level, 0), 1))
                .frame(width: 120)
        }
    }

    private func seekCard(target: Double, delta: Double) -> some View {
        VStack(spacing: 6) {
            if loader.isAvailable {
                // 固定占位，帧还在加载或没有帧时，卡片尺寸不变。
                Color.black.opacity(0.25)
                    .frame(width: ScrubPreviewLoader.previewSize.width, height: ScrubPreviewLoader.previewSize.height)
                    .overlay {
                        if let image = loader.image {
                            Image(decorative: image, scale: 1)
                                .resizable()
                                .scaledToFit()
                        }
                    }
                    .clipShape(.rect(cornerRadius: 8))
            }
            Text(TimeFormat.clock(target))
                .font(.title3.bold())
                .monospacedDigit()
            Text(HUDFormat.seekDetail(delta: delta, duration: model.duration))
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Seek to \(TimeFormat.clock(target))")
        .accessibilityValue(HUDFormat.seekDetail(delta: delta, duration: model.duration))
    }

    private var bottomProgress: some View {
        ProgressView(
            value: min(max(model.currentTime, 0), max(model.duration, 1)),
            total: max(model.duration, 1)
        )
        .padding(.horizontal)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
