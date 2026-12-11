import SwiftUI

/// 「继续观看」行：缩略图、文件名、剩余时间和播放图标。整行是一个导航链接，播放页自己从断点继续。
struct ContinueWatchingRow: View {
    let video: LibraryVideo
    /// 缩略图在行自己的 body 里读，理由同 `VideoRow.previews`。
    let previews: MediaPreviewLoader
    let position: Double
    let duration: Double

    @ScaledMetric(relativeTo: .body) private var thumbnailWidth = 136.0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // 辅助功能字号下缩略图跟着放大会把文字挤没，改成缩略图在上、占满行宽。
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
