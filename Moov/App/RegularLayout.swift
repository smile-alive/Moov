import SwiftUI

extension EnvironmentValues {
    /// iPad 和 iPhone Duo 内屏为 true。Pro Max 横屏只有宽度是 regular，所以还要判断高度。
    var isRegularLayout: Bool { horizontalSizeClass == .regular && verticalSizeClass == .regular }
}
