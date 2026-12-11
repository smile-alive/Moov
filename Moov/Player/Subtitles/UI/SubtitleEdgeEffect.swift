import SwiftUI

/// 字幕文字的边缘效果，取值对应系统字幕样式里的「文本边缘样式」。
struct SubtitleEdgeEffect: ViewModifier {
    let edge: SystemCaptionStyle.Edge

    func body(content: Content) -> some View {
        switch edge {
        case .none:
            content
        case .uniform:
            content
                .shadow(color: .black, radius: 0, x: 1, y: 1)
                .shadow(color: .black, radius: 0, x: -1, y: -1)
                .shadow(color: .black, radius: 2)
        case .dropShadow:
            content.shadow(color: .black.opacity(0.8), radius: 2, x: 2, y: 2)
        case .raised:
            content
                .shadow(color: .white.opacity(0.5), radius: 0, x: -1, y: -1)
                .shadow(color: .black, radius: 0, x: 1, y: 1)
        case .depressed:
            content
                .shadow(color: .black, radius: 0, x: -1, y: -1)
                .shadow(color: .white.opacity(0.5), radius: 0, x: 1, y: 1)
        }
    }
}
