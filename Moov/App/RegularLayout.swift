import SwiftUI

extension EnvironmentValues {
    /// 宽高都是 regular，即 iPad 和 iPhone Duo 内屏。Pro Max 横屏只有宽度是 regular，不算在内。
    var isRegularLayout: Bool { horizontalSizeClass == .regular && verticalSizeClass == .regular }
}
