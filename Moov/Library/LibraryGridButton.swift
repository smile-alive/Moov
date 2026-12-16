import SwiftUI

/// 编辑时点按切换选中，平时打开。网格没有列表的多选，只能自己处理。
struct LibraryGridButton<Label: View>: View {
    let url: URL
    let route: LibraryRoute
    let model: LibraryFolderModel
    @Binding var path: [LibraryRoute]
    @ViewBuilder let label: Label

    var body: some View {
        Button(action: open) {
            label
        }
        .buttonStyle(.plain)
    }

    private func open() {
        if model.isEditing {
            model.selection.formSymmetricDifference([url])
        } else {
            path.append(route)
        }
    }
}
