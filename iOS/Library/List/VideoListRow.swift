import SwiftUI

struct VideoListRow: View {
    let video: LibraryVideo
    let subfolder: String?
    let previews: MediaPreviewLoader
    let model: LibraryFolderModel
    @Binding var path: [LibraryRoute]

    var body: some View {
        let url = video.file.url
        // 缩略图在 `VideoRow` 内读取，生成时不重算这一层的菜单和链接。
        NavigationLink(value: LibraryRoute.video(video.file)) {
            VideoRow(video: video, previews: previews, progress: model.progress(of: video), subfolder: subfolder)
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .contextMenu {
            Section {
                Button("Play", systemImage: "play") { path.append(.video(video.file)) }
                Button("Media Info", systemImage: "info.circle") { model.infoVideo = video }
            }
            ItemMenuSections(model: model, url: url, renameText: video.file.name, fileExtension: url.pathExtension)
        } preview: {
            VideoMenuPreview(video: video, previews: previews)
        }
        .swipeActions { SwipeDeleteButton(model: model, url: url) }
    }
}
