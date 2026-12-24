import SwiftUI

/// SwiftUI 会在数据变化前先移除带 `destructive` 操作的行，确认或统计数量期间行会闪回。
struct SwipeDeleteButton: View {
    let model: LibraryFolderModel
    let url: URL

    var body: some View {
        Button("Delete", systemImage: "trash") { model.requestDelete([url], anchor: url) }
            .tint(.red)
    }
}
