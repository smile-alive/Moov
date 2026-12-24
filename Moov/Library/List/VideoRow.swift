import SwiftUI

struct VideoRow: View {
    let video: LibraryVideo
    let previews: MediaPreviewLoader
    let progress: Double?
    var subfolder: String?

    @ScaledMetric(relativeTo: .body) private var thumbnailWidth = 112.0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let preview = previews.previews[video.cacheKey]
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        layout {
            VideoThumbnail(preview: preview)
                .rowSized(width: isStacked ? nil : thumbnailWidth)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: video.file.name)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    Text(verbatim: MediaInfo.summary(preview?.info, fileExtension: video.file.url.pathExtension))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let subfolder {
                        // `Label` 会为图标预留一列，还会改变行分隔线的起点。
                        HStack(spacing: 4) {
                            Image(systemName: "folder")
                                .accessibilityHidden(true)
                            Text(verbatim: subfolder)
                                .truncationMode(.middle)
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if let progress {
                    WatchProgressRing(progress: progress)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(progress.map { Text("\(Int(($0 * 100).rounded()))% watched") } ?? Text(verbatim: ""))
        .task(id: video.cacheKey) { previews.request(video) }
        .onDisappear { previews.cancel(video) }
    }
}
