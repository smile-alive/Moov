import MediaAccessibility
import SwiftUI
import UIKit

/// 系统「辅助功能 → 字幕与隐藏式字幕 → 样式」里用户选中的样式。
/// 引擎只交出字幕文字，绘制在 SwiftUI 里完成，所以要自己把这些偏好翻译成 SwiftUI 样式。
struct SystemCaptionStyle: Equatable {
    enum Edge: Equatable {
        case none, raised, depressed, uniform, dropShadow
    }

    var fontDescriptor: UIFontDescriptor
    var relativeSize: Double
    var foreground: Color
    var background: Color
    var window: Color
    var windowCornerRadius: Double
    var edge: Edge

    static let changedNotification = Notification.Name(kMACaptionAppearanceSettingsChangedNotification as String)

    static func current() -> SystemCaptionStyle {
        let domain = MACaptionAppearanceDomain.user
        func color(_ cg: CGColor, opacity: CGFloat) -> Color {
            Color(cgColor: cg).opacity(opacity)
        }
        let descriptor = MACaptionAppearanceCopyFontDescriptorForStyle(domain, nil, .default).takeRetainedValue()
        let edge: Edge =
            switch MACaptionAppearanceGetTextEdgeStyle(domain, nil) {
            case .none: .none
            case .raised: .raised
            case .depressed: .depressed
            case .dropShadow: .dropShadow
            // 未定义时按 Moov 原来的描边画，保证白字在亮画面上也能看清。
            default: .uniform
            }
        return SystemCaptionStyle(
            fontDescriptor: descriptor as UIFontDescriptor,
            relativeSize: MACaptionAppearanceGetRelativeCharacterSize(domain, nil),
            foreground: color(
                MACaptionAppearanceCopyForegroundColor(domain, nil).takeRetainedValue(),
                opacity: MACaptionAppearanceGetForegroundOpacity(domain, nil)
            ),
            background: color(
                MACaptionAppearanceCopyBackgroundColor(domain, nil).takeRetainedValue(),
                opacity: MACaptionAppearanceGetBackgroundOpacity(domain, nil)
            ),
            window: color(
                MACaptionAppearanceCopyWindowColor(domain, nil).takeRetainedValue(),
                opacity: MACaptionAppearanceGetWindowOpacity(domain, nil)
            ),
            windowCornerRadius: MACaptionAppearanceGetWindowRoundedCornerRadius(domain, nil),
            edge: edge
        )
    }
}
