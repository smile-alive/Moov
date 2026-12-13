import SwiftUI

struct FolderRow: View {
    let folder: LibraryFolder

    @ScaledMetric(relativeTo: .body) private var tileWidth: CGFloat = 112
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let width = dynamicTypeSize.isAccessibilitySize ? nil : tileWidth.rounded()
        HStack {
            Image(systemName: "folder.fill")
                .font(.title)
                .foregroundStyle(.tint)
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
