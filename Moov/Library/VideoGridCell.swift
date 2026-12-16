import SwiftUI

/// iPhone Duo 内屏片库网格中的视频格。
struct VideoGridCell: View {
    let video: LibraryVideo
    let previews: MediaPreviewLoader
    let progress: Double?
    var subfolder: String?
    /// 继续观看时显示剩余时长，代替格式摘要。
    var remaining: Double?
    /// 编辑时为是否选中，平时为 nil。
    var isSelected: Bool?

    var body: some View {
        let preview = previews.previews[video.cacheKey]
        VStack(alignment: .leading, spacing: 8) {
            VideoThumbnail(preview: preview)
                .overlay(alignment: .topTrailing) {
                    if let isSelected {
                        SelectionMark(isSelected: isSelected)
                    }
                }
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: video.file.name)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    Group {
                        if let remaining {
                            Text("\(TimeFormat.clock(remaining)) left")
                        } else {
                            Text(
                                verbatim: MediaInfo.summary(preview?.info, fileExtension: video.file.url.pathExtension))
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    if let subfolder {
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
                if let progress, remaining == nil {
                    WatchProgressRing(progress: progress)
                }
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityValue(progress.map { Text("\(Int(($0 * 100).rounded()))% watched") } ?? Text(verbatim: ""))
        .accessibilityAddTraits(isSelected == true ? .isSelected : [])
        .task(id: video.cacheKey) { previews.request(video) }
        .onDisappear { previews.cancel(video) }
    }
}
