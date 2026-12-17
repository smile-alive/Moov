import SwiftUI

struct VideoListRow: View {
    let video: LibraryVideo
    let subfolder: String?
    let previews: MediaPreviewLoader
    @Bindable var model: LibraryFolderModel
    @Binding var path: [LibraryRoute]

    var body: some View {
        let url = video.file.url
        // 缩略图在 `VideoRow` 内读取，每生成一张只刷新对应的行。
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
        .deletionConfirmation($model.deletion, anchor: url, onConfirm: model.confirmDelete)
    }
}
