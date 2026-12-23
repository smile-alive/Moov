import AetherEngine
import SwiftUI

struct SubtitleTextBlock: View {
    let model: PlayerModel
    let cues: [SubtitleCue]
    let insets: EdgeInsets
    let size: CGSize
    /// 视频画面在容器内的实际区域。
    let picture: CGRect
    let liftAnimation: Animation?

    @AppStorage(PlayerSettings.Key.subtitleFontScale) private var fontScale = PlayerSettings.Default.subtitleFontScale
    @AppStorage(PlayerSettings.Key.subtitleOutline) private var outline = PlayerSettings.Default.subtitleOutline
    @AppStorage(PlayerSettings.Key.subtitleBottomMargin) private var bottomMargin = PlayerSettings.Default
        .subtitleBottomMargin
    @AppStorage(PlayerSettings.Key.subtitleUsesSystemStyle) private var usesSystemStyle =
        PlayerSettings.Default.subtitleUsesSystemStyle
    @ScaledMetric(relativeTo: .title3) private var baseSize = 20.0

    /// 叠加用户设置的底边距会让字幕离控件太远。
    private static let controlsGap: CGFloat = 8

    /// 竖屏播放横向视频时，按画面高度等比缩放会让字号降到约 11 pt，难以阅读。
    private static let portraitFontRatio = 0.7
    private static let portraitMarginRatio = 0.5

    /// 字号按 iPhone 横屏的画面宽度设定，iPad 的画面宽得多，不放大字幕会显得很小。
    private static let referencePictureWidth = 800.0
    private static let maxEnlargement = 1.6

    /// 按未缩放的画面算，双指缩放画面时字幕不跟着变。
    private var enlargement: Double {
        let width = picture.width / model.zoomScale
        return min(max(width / Self.referencePictureWidth, 1), Self.maxEnlargement)
    }

    private var ignoresUserStyle: Bool { model.subtitles.activeTrack?.ignoresUserStyle ?? false }

    private var bottomProgressShown: Bool {
        if case .seek = model.hud, model.isScrubbing, !model.controlsVisible { return true }
        return false
    }

    /// 竖屏播放时画面底边可能高于屏幕底边，字幕还要避开安全区内的控件和进度条。
    private func bottomOffset(margin: CGFloat) -> CGFloat {
        let pictureGap = max(0, size.height - picture.maxY)
        let clearance: CGFloat
        if model.controlsCoverSubtitles {
            clearance = insets.bottom + model.bottomControlsHeight + Self.controlsGap
        } else {
            clearance = margin + (bottomProgressShown ? insets.bottom : 0)
        }
        return max(pictureGap + margin, clearance)
    }

    var body: some View {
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
        SystemCaptionStyleReader { system in
            SubtitleText(
                text: lines.joined(separator: "\n"),
                baseSize: (portrait ? baseSize * Self.portraitFontRatio : baseSize) * enlargement,
                fontScale: scale,
                outline: outlined,
                system: usesSystemStyle && !ignoresUserStyle ? system : nil
            )
            // 空文本也会显示系统字幕的背景框。
            .opacity(lines.isEmpty ? 0 : 1)
        }
        .padding(.horizontal, max(insets.leading, insets.trailing) + 16)
        // 书本姿态下文字跨过折痕难以阅读，挪到控件那一侧。
        .frame(width: max(0, size.width - model.bookFoldLeading), height: size.height, alignment: .bottom)
        .frame(width: size.width, height: size.height, alignment: .bottomTrailing)
        .padding(.bottom, bottomOffset(margin: margin))
        .frame(width: size.width, height: size.height, alignment: .bottom)
        .animation(liftAnimation, value: model.controlsCoverSubtitles)
        .animation(liftAnimation, value: bottomProgressShown)
    }
}
