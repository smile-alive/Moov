import SwiftUI
import UIKit

/// 纯文本字幕的绘制样式，播放页字幕和设置页预览共用，预览才可信。
struct SubtitleText: View {
    let text: String
    let baseSize: Double
    let fontScale: Double
    let outline: Bool
    /// 非 nil 时按系统字幕样式绘制，忽略 `fontScale` 和 `outline`。
    let system: SystemCaptionStyle?

    var body: some View {
        if let system {
            let size = baseSize * system.relativeSize
            Text(text)
                .foregroundStyle(system.foreground)
                .modifier(SubtitleEdgeEffect(edge: system.edge))
                // 字形底色单独放一层，免得边缘效果的阴影把底色块也描一圈。
                .background {
                    Text(glyphBackground(system.background))
                        .foregroundStyle(.clear)
                        .accessibilityHidden(true)
                }
                .font(Font(UIFont(descriptor: system.fontDescriptor, size: size)))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(system.window, in: .rect(cornerRadius: system.windowCornerRadius))
        } else {
            Text(text)
                .font(.system(size: baseSize * fontScale, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .modifier(SubtitleEdgeEffect(edge: outline ? .uniform : .none))
        }
    }

    /// 系统的「背景」是每个字形后面的底色，不是整块方框，所以按文字 run 上色。
    private func glyphBackground(_ color: Color) -> AttributedString {
        var string = AttributedString(text)
        string.backgroundColor = color
        return string
    }
}
