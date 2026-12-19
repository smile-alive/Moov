import AetherEngine
import SwiftUI

struct SubtitleOverlay: View {
    let model: PlayerModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: PlayerModel) {
        self.model = model
    }

    private var liftAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.2) }

    var body: some View {
        // 内层忽略了安全区，读到的 `safeAreaInsets` 为零。
        GeometryReader { safe in
            let insets = safe.safeAreaInsets
            GeometryReader { proxy in
                if model.subtitles.activeTrackID != nil {
                    let picture = pictureRect(in: proxy.size)
                    TimelineView(.periodic(from: .now, by: 0.1)) { context in
                        let cues = model.subtitles.activeCues(at: context.date)
                        ZStack(alignment: .topLeading) {
                            SubtitleTextBlock(
                                model: model,
                                cues: cues,
                                insets: insets,
                                size: proxy.size,
                                picture: picture,
                                liftAnimation: liftAnimation
                            )
                            ForEach(cues) { cue in
                                if case .image(let image) = cue.body {
                                    SubtitleBitmapView(
                                        model: model,
                                        image: image,
                                        container: proxy.size,
                                        insets: insets,
                                        picture: picture,
                                        liftAnimation: liftAnimation
                                    )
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

    private func pictureRect(in container: CGSize) -> CGRect {
        let surface = CGSize(width: container.width * model.zoomScale, height: container.height * model.zoomScale)
        let surfaceOrigin = CGPoint(
            x: (container.width - surface.width) / 2 + model.zoomOffset.width,
            y: (container.height - surface.height) / 2 + model.zoomOffset.height)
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
