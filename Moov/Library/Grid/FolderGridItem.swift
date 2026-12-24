import SwiftUI

struct FolderGridItem: View {
    let folder: LibraryFolder
    @Bindable var model: LibraryFolderModel
    @Binding var path: [LibraryRoute]

    var body: some View {
        LibraryGridButton(url: folder.url, route: .folder(folder.url), model: model, path: $path) {
            FolderGridCell(folder: folder, isSelected: model.isEditing ? model.selection.contains(folder.url) : nil)
        }
        .contextMenu {
            ItemMenuSections(model: model, url: folder.url, renameText: folder.name, fileExtension: nil)
        }
        .deletionConfirmation($model.deletion, anchor: folder.url, onConfirm: model.confirmDelete)
    }
}
