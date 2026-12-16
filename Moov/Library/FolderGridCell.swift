import SwiftUI

/// iPhone Duo 内屏片库网格中的文件夹格。
struct FolderGridCell: View {
    let folder: LibraryFolder
    /// 编辑时为是否选中，平时为 nil。
    var isSelected: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle()
                .fill(.quaternary)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    Image(systemName: "folder.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.tint)
                }
                .clipShape(.rect(cornerRadius: 6))
                .overlay(alignment: .topTrailing) {
                    if let isSelected {
                        SelectionMark(isSelected: isSelected)
                    }
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: folder.name)
                    .lineLimit(2)
                    .truncationMode(.middle)
                Text("\(folder.videoCount) videos")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected == true ? .isSelected : [])
    }
}
