import SwiftUI

struct ContinueWatchingRow: View {
    let video: LibraryVideo
    let previews: MediaPreviewLoader
    let position: Double
    let duration: Double

    @ScaledMetric(relativeTo: .body) private var thumbnailWidth = 136.0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        layout {
            VideoThumbnail(preview: previews.previews[video.cacheKey])
                .rowSized(width: isStacked ? nil : thumbnailWidth)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: video.file.name)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    Text("\(TimeFormat.clock(duration - position)) left")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.circle.fill")
                    .font(.title)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
        .task(id: video.cacheKey) { previews.request(video) }
        .onDisappear { previews.cancel(video) }
    }
}
