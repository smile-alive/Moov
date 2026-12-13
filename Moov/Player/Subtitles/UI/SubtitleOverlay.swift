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

    private var controlsLift: CGFloat { model.controlsVisible ? model.bottomControlsHeight : 0 }

    /// 叠加用户设置的底边距会让字幕离控件太远。
    private static let controlsGap: CGFloat = 8

    /// 竖屏播放横向视频时，按画面高度等比缩放会让字号降到约 11 pt，难以阅读。
    private static let portraitFontRatio = 0.7
    private static let portraitMarginRatio = 0.5

    private var bottomProgressShown: Bool {
        if case .seek = model.hud, model.isScrubbing, !model.controlsVisible { return true }
        return false
    }

    /// 竖屏播放时画面底边可能高于屏幕底边，字幕还要避开安全区内的控件和进度条。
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

    private var liftAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.2) }

    private var ignoresUserStyle: Bool { model.subtitles.activeTrack?.ignoresUserStyle ?? false }

    var body: some View {
        // 内层忽略了安全区，读到的 `safeAreaInsets` 为零。
        GeometryReader { safe in
            let insets = safe.safeAreaInsets
            GeometryReader { proxy in
                if model.subtitles.activeTrackID != nil {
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
            // 空文本也会显示系统字幕的背景框。
            .opacity(lines.isEmpty ? 0 : 1)
        }
        .padding(.horizontal, max(insets.leading, insets.trailing) + 16)
        .frame(width: size.width, height: size.height, alignment: .bottom)
        .padding(.bottom, bottomOffset(insets: insets, margin: margin, size: size))
        .frame(width: size.width, height: size.height, alignment: .bottom)
        .animation(liftAnimation, value: model.controlsVisible)
        .animation(liftAnimation, value: bottomProgressShown)
    }

    /// PGS 和 DVB 字幕按画布宽度缩放，未校正变形。需用真实 .sup 样本验证定位。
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
        let overlap = model.controlsVisible ? max(0, frame.maxY - (container.height - insets.bottom - controlsLift)) : 0
        Image(decorative: image.cgImage, scale: 1)
            .resizable()
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY - overlap)
            .animation(liftAnimation, value: model.controlsVisible)
    }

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
