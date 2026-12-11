import SwiftUI

/// 文件夹行。图标放在和视频缩略图同尺寸、同底色的色块里，使两种行对齐。
struct FolderRow: View {
    let folder: LibraryFolder

    @ScaledMetric(relativeTo: .body) private var tileWidth: CGFloat = 112
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // 辅助功能字号下视频行改成上下排，没有缩略图列可对齐，色块只包住图标，把宽度留给名字。
        let width = dynamicTypeSize.isAccessibilitySize ? nil : tileWidth.rounded()
        HStack {
            Image(systemName: "folder.fill")
                .font(.title)
                .foregroundStyle(.tint)
                // 高度取整的原因同 VideoThumbnail.rowSized。
                .frame(width: width, height: width.map { ($0 * 9 / 16).rounded() })
                .padding(width == nil ? 10 : 0)
                .background(.quaternary, in: .rect(cornerRadius: 6))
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
        .accessibilityElement(children: .combine)
    }
}
