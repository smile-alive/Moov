import SwiftUI

/// 16:9 缩略图。生成中是空白底，生成失败显示占位图标。观看进度不叠在图上，由行右侧的圆环表示。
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

    /// 列表行里的固定宽度，宽高都取整到整点。带小数的行高会让后面的行错开一个像素，行之间露出一条缝。
    func rowSized(width: CGFloat?) -> some View {
        frame(width: width?.rounded(), height: width.map { ($0 * 9 / 16).rounded() })
    }
}
