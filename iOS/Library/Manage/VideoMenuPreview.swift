import AetherEngine
import SwiftUI

struct VideoMenuPreview: View {
    let video: LibraryVideo
    let previews: MediaPreviewLoader

    @State private var subtitleCount: Int?
    /// 列表缩略图放大会模糊，预览按卡片尺寸重新取帧。
    @State private var sharpThumbnail: UIImage?
    @Environment(\.displayScale) private var displayScale

    private static let width: CGFloat = 320

    var body: some View {
        let preview = previews.previews[video.cacheKey]
        VStack(alignment: .leading, spacing: 0) {
            VideoThumbnail(
                preview: sharpThumbnail.map { MediaPreview(info: preview?.info ?? .unknown, thumbnail: $0) } ?? preview)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: video.file.url.lastPathComponent)
                    .font(.headline)
                    .lineLimit(3)
                    .truncationMode(.middle)
                Text(verbatim: MediaInfo.detail(preview?.info, size: video.size, subtitleCount: subtitleCount))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
        .frame(width: Self.width)
        .task {
            let url = video.file.url
            subtitleCount = try? await OffMain.run { try SubtitleMatcher.matches(for: url).count }
        }
        .task(id: preview?.thumbnail != nil) {
            guard let info = preview?.info, preview?.thumbnail != nil, sharpThumbnail == nil else { return }
            let outcome = await MediaPreviewLoader.still(
                video.file.url, at: info.duration * 0.1, maxWidth: Int(Self.width * displayScale))
            if let image = outcome.image { sharpThumbnail = UIImage(cgImage: image) }
        }
    }
}
