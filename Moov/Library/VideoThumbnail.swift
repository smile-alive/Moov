import SwiftUI

struct VideoThumbnail: View {
    let preview: MediaPreview?

    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay {
                if let image = preview?.thumbnail {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else if preview != nil {
                    Image(systemName: "film")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
            }
            .clipShape(.rect(cornerRadius: 6))
            .accessibilityHidden(true)
    }

    /// 行高带小数时，列表行之间会露出一像素的缝隙。
    func rowSized(width: CGFloat?) -> some View {
        frame(width: width?.rounded(), height: width.map { ($0 * 9 / 16).rounded() })
    }
}
