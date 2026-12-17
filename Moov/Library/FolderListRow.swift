import SwiftUI

struct FolderListRow: View {
    let folder: LibraryFolder
    @Bindable var model: LibraryFolderModel

    var body: some View {
        NavigationLink(value: LibraryRoute.folder(folder.url)) {
            FolderRow(folder: folder)
        }
        .contextMenu {
            ItemMenuSections(model: model, url: folder.url, renameText: folder.name, fileExtension: nil)
        }
        .swipeActions { SwipeDeleteButton(model: model, url: folder.url) }
        .deletionConfirmation($model.deletion, anchor: folder.url, onConfirm: model.confirmDelete)
    }
}
