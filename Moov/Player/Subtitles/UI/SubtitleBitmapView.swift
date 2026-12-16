import AetherEngine
import SwiftUI

/// PGS 和 DVB 字幕按画布宽度缩放，未校正变形。需用真实 .sup 样本验证定位。
struct SubtitleBitmapView: View {
    let model: PlayerModel
    let image: SubtitleImage
    let container: CGSize
    let insets: EdgeInsets
    /// 视频画面在容器内的实际区域。
    let picture: CGRect
    let liftAnimation: Animation?

    private var controlsLift: CGFloat { model.controlsCoverSubtitles ? model.bottomControlsHeight : 0 }

    var body: some View {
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
        let overlap =
            model.controlsCoverSubtitles ? max(0, frame.maxY - (container.height - insets.bottom - controlsLift)) : 0
        Image(decorative: image.cgImage, scale: 1)
            .resizable()
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY - overlap)
            .animation(liftAnimation, value: model.controlsVisible)
    }
}
