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

    /// 控件显示时字幕和控件区的间距；不叠加用户的底边距，否则字幕离控件太远。
    private static let controlsGap: CGFloat = 8

    /// 字号和底边距按画面高度定（WebVTT 默认字号是画面高度的 5%，横屏 20 pt 正好如此）。
    /// 竖屏播横向视频时画面只有横屏的一半多高，按同样比例算约 11 pt，太小难读，
    /// 所以字号取 0.7 倍（约 14 pt，接近 BBC 指南里小屏手机的 6.25%），底边距取 0.5 倍。
    private static let portraitFontRatio = 0.7
    private static let portraitMarginRatio = 0.5

    /// 横滑 seek 时 HUD 在安全区底边画进度条（见 PlayerHUDLayer.bottomProgress）。
    private var bottomProgressShown: Bool {
        if case .seek = model.hud, model.isScrubbing, !model.controlsVisible { return true }
        return false
    }

    /// 字幕压在画面底边内侧；竖屏播横向视频时画面只占中间一条，所以先从画面底边起算。
    /// 再避开屏幕底部的东西：平时 Home 指示条自动隐藏，从屏幕底边算底边距；
    /// 进度条或控件在安全区里，出现时把底部 inset 和它们的高度计入。
    private func bottomOffset(insets: EdgeInsets, margin: CGFloat, size: CGSize) -> CGFloat {
        let pictureGap = max(0, size.height - pictureRect(in: size).maxY)
        let clearance: CGFloat
        if model.controlsVisible {
            clearance = insets.bottom + model.bottomControlsHeight + Self.controlsGap
        } else {
            clearance = margin + (bottomProgressShown ? insets.bottom : 0)
        }
        return max(pictureGap + margin, clearance)
    }

    /// 避让控件的位移可达 100 pt 以上；开了「减弱动态效果」就直接跳到新位置。
    private var liftAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.2) }

    /// 和字幕面板禁用样式设置的条件相同，这类轨道按默认样式绘制。
    private var ignoresUserStyle: Bool { model.subtitles.activeTrack?.ignoresUserStyle ?? false }

    var body: some View {
        // 忽略安全区的 GeometryReader 拿到的 safeAreaInsets 是 0，所以 inset 由外层不忽略安全区的 reader 读取。
        GeometryReader { safe in
            let insets = safe.safeAreaInsets
            GeometryReader { proxy in
                if model.subtitles.activeTrackID != nil {
                    // 10 Hz 刷新，让字幕在引擎 4 Hz / 10 Hz 的回调之间也能切换；字幕关闭时不刷新。
                    TimelineView(.periodic(from: .now, by: 0.1)) { context in
                        let cues = model.subtitles.activeCues(at: context.date)
                        ZStack(alignment: .topLeading) {
                            textBlock(cues: cues, insets: insets, size: proxy.size)
                            ForEach(cues) { cue in
                                if case .image(let image) = cue.body {
                                    bitmap(image, container: proxy.size, insets: insets)
                                }
                            }
                        }
                    }
                }
            }
            .ignoresSafeArea()
        }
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
        let portrait = size.height > size.width
        let margin =
            (ignoresUserStyle ? PlayerSettings.Default.subtitleBottomMargin : bottomMargin)
            * (portrait ? Self.portraitMarginRatio : 1)
        return SystemCaptionStyleReader { system in
            SubtitleText(
                text: lines.joined(separator: "\n"),
                baseSize: portrait ? baseSize * Self.portraitFontRatio : baseSize,
                fontScale: scale,
                outline: outlined,
                system: usesSystemStyle && !ignoresUserStyle ? system : nil
            )
            // 没有字幕时不画系统样式的底框。
            .opacity(lines.isEmpty ? 0 : 1)
        }
        .padding(.horizontal, max(insets.leading, insets.trailing) + 16)
        .frame(width: size.width, height: size.height, alignment: .bottom)
        .padding(.bottom, bottomOffset(insets: insets, margin: margin, size: size))
        .frame(width: size.width, height: size.height, alignment: .bottom)
        .animation(liftAnimation, value: model.controlsVisible)
        .animation(liftAnimation, value: bottomProgressShown)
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
