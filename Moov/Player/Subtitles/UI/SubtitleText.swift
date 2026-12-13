import SwiftUI
import UIKit

struct SubtitleText: View {
    let text: String
    let baseSize: Double
    let fontScale: Double
    let outline: Bool
    let system: SystemCaptionStyle?

    var body: some View {
        if let system {
            let size = baseSize * system.relativeSize
            Text(text)
                .foregroundStyle(system.foreground)
                .modifier(SubtitleEdgeEffect(edge: system.edge))
                // 单独绘制字形底色，避免描边阴影包围整个色块。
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

    /// 系统字幕的背景色只覆盖字形，窗口颜色才覆盖整块字幕。
    private func glyphBackground(_ color: Color) -> AttributedString {
        var string = AttributedString(text)
        string.backgroundColor = color
        return string
    }
}
