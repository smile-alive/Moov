import SwiftUI

/// 视频行和文件夹行共用的上下文菜单分区：管理（重命名、移动）与删除。
struct ItemMenuSections: View {
    let model: LibraryFolderModel
    let url: URL
    let renameText: String
    let fileExtension: String?

    var body: some View {
        Section {
            Button("Rename", systemImage: "pencil") {
                model.requestRename(url, text: renameText, fileExtension: fileExtension)
            }
            Button("Move To…", systemImage: "folder") { model.requestMove([url]) }
        }
        Section {
            Button("Delete", systemImage: "trash", role: .destructive) { model.requestDelete([url], anchor: url) }
        }
    }
}
