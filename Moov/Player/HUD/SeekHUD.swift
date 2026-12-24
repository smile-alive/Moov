import SwiftUI

/// 拖动进度时的预览帧和时间。
struct SeekHUD: View {
    let target: Double
    let delta: Double
    let duration: Double
    let videoAspect: CGFloat?
    let loader: ScrubPreviewLoader?

    @Environment(\.isRegularLayout) private var isRegularLayout

    var body: some View {
        VStack(spacing: 10) {
            if let loader, loader.isAvailable {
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
                Text(verbatim: " / \(TimeFormat.clock(duration))")
                    .foregroundStyle(.white.opacity(0.7))
            }
            .font(.title3.bold())
            .monospacedDigit()
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.5), radius: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Seek to \(TimeFormat.clock(target))")
        .accessibilityValue(HUDFormat.seekDetail(delta: delta, duration: duration))
    }

    private var previewFrameSize: CGSize {
        // 宽高都是 regular 时放大 1.5 倍。预览帧按 3 倍宽度解码，放大后在 2x 屏上仍不糊。
        let scale = isRegularLayout ? 1.5 : 1
        let box = CGSize(
            width: ScrubPreviewLoader.previewSize.width * scale, height: ScrubPreviewLoader.previewSize.height * scale)
        guard let videoAspect, videoAspect > 0 else { return box }
        return videoAspect > box.width / box.height
            ? CGSize(width: box.width, height: (box.width / videoAspect).rounded())
            : CGSize(width: (box.height * videoAspect).rounded(), height: box.height)
    }
}
