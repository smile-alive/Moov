import SwiftUI

/// 网格编辑时缩略图角上的勾选圈，样式与列表多选一致。
struct SelectionMark: View {
    let isSelected: Bool

    var body: some View {
        Group {
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .tint)
            } else {
                // 缩略图可能很亮，白圈需要阴影才看得清。
                Image(systemName: "circle")
                    .foregroundStyle(.white)
                    .shadow(radius: 2)
            }
        }
        .font(.title2)
        .padding(8)
        .accessibilityHidden(true)
    }
}
