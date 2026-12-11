import AetherEngine
import SwiftUI

struct SubtitleOverlay: View {
    let model: PlayerModel

    @AppStorage(PlayerSettings.Key.subtitleFontScale) private var fontScale = PlayerSettings.Default.subtitleFontScale
    @AppStorage(PlayerSettings.Key.subtitleOutline) private var outline = PlayerSettings.Default.subtitleOutline
    @AppStorage(PlayerSettings.Key.subtitleBottomMargin) private var bottomMargin = PlayerSettings.Default
        .subtitleBottomMargin
    @AppStorage(PlayerSettings.Key.subtitleUsesSystemStyle) private var usesSystemStyle =
        PlayerSettings.Default.subtitleUsesSystemStyle
    @ScaledMetric(relativeTo: .title3) private var baseSize = 20.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: PlayerModel) {
        self.model = model
    }

    /// 控件区紧贴安全区底边，所以从安全区底边起抬高它的实测高度即可避开。
    private var controlsLift: CGFloat { model.controlsVisible ? model.bottomControlsHeight : 0 }

    /// 避让控件的位移可达 100 pt 以上；开了「减弱动态效果」就直接跳到新位置。
    private var liftAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.2) }

    /// 和字幕面板禁用样式设置的条件相同：这类轨道按默认样式绘制。
    private var ignoresUserStyle: Bool { model.subtitles.activeTrack?.ignoresUserStyle ?? false }

    var body: some View {
        GeometryReader { proxy in
            if model.subtitles.activeTrackID != nil {
                // 10 Hz 刷新，让字幕在引擎 4 Hz / 10 Hz 的回调之间也能切换；字幕关闭时不刷新。
                TimelineView(.periodic(from: .now, by: 0.1)) { context in
                    let cues = model.subtitles.activeCues(at: context.date)
                    ZStack(alignment: .topLeading) {
                        textBlock(cues: cues, insets: proxy.safeAreaInsets, size: proxy.size)
                        ForEach(cues) { cue in
                            if case .image(let image) = cue.body {
                                bitmap(image, container: proxy.size, insets: proxy.safeAreaInsets)
                            }
                        }
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func textBlock(cues: [SubtitleCue], insets: EdgeInsets, size: CGSize) -> some View {
        let lines = cues.compactMap { cue -> String? in
            switch cue.body {
            case .text(let text): text
            case .richText(let runs): runs.map(\.text).joined()
            case .image: nil
            }
        }
        let scale = ignoresUserStyle ? PlayerSettings.Default.subtitleFontScale : fontScale
        let outlined = ignoresUserStyle ? PlayerSettings.Default.subtitleOutline : outline
        let margin = ignoresUserStyle ? PlayerSettings.Default.subtitleBottomMargin : bottomMargin
        return SystemCaptionStyleReader { system in
            SubtitleText(
                text: lines.joined(separator: "\n"),
                baseSize: baseSize,
                fontScale: scale,
                outline: outlined,
                system: usesSystemStyle && !ignoresUserStyle ? system : nil
            )
            // 没有字幕时不画系统样式的底框。
            .opacity(lines.isEmpty ? 0 : 1)
        }
        .padding(.horizontal, max(insets.leading, insets.trailing) + 16)
        .frame(width: size.width, height: size.height, alignment: .bottom)
        .padding(.bottom, insets.bottom + margin + controlsLift)
        .frame(width: size.width, height: size.height, alignment: .bottom)
        .animation(liftAnimation, value: model.controlsVisible)
    }

    /// shortcut: PGS/DVB 映射很粗糙（按画布宽度对齐、在画面上居中、不做变形校正），没有样本可测；拿到真实 .sup 后验证。
    @ViewBuilder
    private func bitmap(_ image: SubtitleImage, container: CGSize, insets: EdgeInsets) -> some View {
        let picture = pictureRect(in: container)
        let canvas = image.canvasSize
        let canvasHeight = canvas.width > 0 ? picture.width * canvas.height / canvas.width : picture.height
        let canvasRect = CGRect(
            x: picture.minX,
            y: picture.midY - canvasHeight / 2,
            width: picture.width,
            height: canvasHeight
        )
        let frame = CGRect(
            x: canvasRect.minX + image.position.minX * canvasRect.width,
            y: canvasRect.minY + image.position.minY * canvasRect.height,
            width: image.position.width * canvasRect.width,
            height: image.position.height * canvasRect.height
        )
        // 控制栏显示时，只抬高到刚好避开底部栏。
        let overlap = model.controlsVisible ? max(0, frame.maxY - (container.height - insets.bottom - controlsLift)) : 0
        Image(decorative: image.cgImage, scale: 1)
            .resizable()
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY - overlap)
            .animation(liftAnimation, value: model.controlsVisible)
    }

    /// 缩放后画面内按 aspect-fit 排布的视频区域，PlayerView 会把它在容器里居中。
    private func pictureRect(in container: CGSize) -> CGRect {
        let surface = CGSize(width: container.width * model.zoomScale, height: container.height * model.zoomScale)
        let surfaceOrigin = CGPoint(
            x: (container.width - surface.width) / 2, y: (container.height - surface.height) / 2)
        guard let aspect = model.videoAspect, aspect > 0, surface.height > 0 else {
            return CGRect(origin: surfaceOrigin, size: surface)
        }
        let size =
            surface.width / surface.height > aspect
            ? CGSize(width: surface.height * aspect, height: surface.height)
            : CGSize(width: surface.width, height: surface.width / aspect)
        return CGRect(
            x: surfaceOrigin.x + (surface.width - size.width) / 2,
            y: surfaceOrigin.y + (surface.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }
}
