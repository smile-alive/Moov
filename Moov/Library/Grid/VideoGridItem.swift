import SwiftUI

/// 网格没有左滑删除，删除放在长按菜单和编辑模式的底栏里。
struct VideoGridItem: View {
    let video: LibraryVideo
    let subfolder: String?
    let previews: MediaPreviewLoader
    @Bindable var model: LibraryFolderModel
    @Binding var path: [LibraryRoute]

    var body: some View {
        let url = video.file.url
        LibraryGridButton(url: url, route: .video(video.file), model: model, path: $path) {
            VideoGridCell(
                video: video, previews: previews, progress: model.progress(of: video), subfolder: subfolder,
                isSelected: model.isEditing ? model.selection.contains(url) : nil)
        }
        .contextMenu {
            Section {
                Button("Play", systemImage: "play") { path.append(.video(video.file)) }
                Button("Media Info", systemImage: "info.circle") { model.infoVideo = video }
            }
            ItemMenuSections(model: model, url: url, renameText: video.file.name, fileExtension: url.pathExtension)
        } preview: {
            VideoMenuPreview(video: video, previews: previews)
        }
        .deletionConfirmation($model.deletion, anchor: url, onConfirm: model.confirmDelete)
    }
}
