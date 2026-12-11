import SwiftUI

/// 视频行：缩略图、不含扩展名的文件名、「时长 · 容器 · 分辨率」，看过的在右侧显示进度圆环；
/// 搜索结果另外标出所在子文件夹。
struct VideoRow: View {
    let video: LibraryVideo
    /// 缩略图在行自己的 body 里读，这样每生成一张时重算的是屏幕上的几行，不是要过滤、排序整个列表的父视图。
    let previews: MediaPreviewLoader
    let progress: Double?
    var subfolder: String?

    @ScaledMetric(relativeTo: .body) private var thumbnailWidth = 112.0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let preview = previews.previews[video.cacheKey]
        // 辅助功能字号下缩略图跟着放大会把文字挤没，改成缩略图在上、占满行宽。
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        layout {
            VideoThumbnail(preview: preview)
                .rowSized(width: isStacked ? nil : thumbnailWidth)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: video.file.name)
                        .lineLimit(2)
                        // 剧集名的区别常在结尾（集数），截中间。
                        .truncationMode(.middle)
                    Text(verbatim: MediaInfo.summary(preview?.info, fileExtension: video.file.url.pathExtension))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let subfolder {
                        // 不用 Label，因为列表里的 Label 会把图标放进一列宽槽，还把行分隔线对到它的文字上。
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
