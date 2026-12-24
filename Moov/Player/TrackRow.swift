import SwiftUI

/// 带勾选标记的轨道行，音轨和字幕面板共用。
struct TrackRow: View {
    let title: String
    let detail: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .foregroundStyle(Color.primary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    if let detail, !detail.isEmpty {
                        Text(detail).font(.footnote).foregroundStyle(Color.secondary)
                    }
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true)
                }
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
