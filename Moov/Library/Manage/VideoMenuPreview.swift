import SwiftUI

/// 视频行长按菜单的预览：缩略图、文件名、「时长 · 分辨率 编码 HDR · 文件大小 · 字幕数」。
struct VideoMenuPreview: View {
    let video: LibraryVideo
    /// 缩略图在这里读，不由列表传入，理由同 `VideoRow.previews`。
    let previews: MediaPreviewLoader

    /// 打开时会自动加载的字幕数（和播放器同一套匹配和去重），打开预览时在后台读目录；读不到时不显示这一项。
    @State private var subtitleCount: Int?

    var body: some View {
        let preview = previews.previews[video.cacheKey]
        VStack(alignment: .leading, spacing: 0) {
            VideoThumbnail(preview: preview)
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
        .frame(width: 320)
        .task {
            let url = video.file.url
            subtitleCount = try? await OffMain.run { try SubtitleMatcher.matches(for: url).count }
        }
    }
}
