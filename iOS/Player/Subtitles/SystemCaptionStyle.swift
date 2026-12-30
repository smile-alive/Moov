import MediaAccessibility
import SwiftUI
import UIKit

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
            // 亮色画面上的白字需要描边。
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
