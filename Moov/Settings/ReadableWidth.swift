import SwiftUI

/// iPad 上表单的行会横跨整个窗口，标签和右侧的值离得太远。
struct ReadableWidth: ViewModifier {
    private static let maxWidth: CGFloat = 680

    @State private var margin: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width in
                margin = max(0, (width - Self.maxWidth) / 2)
            }
    }
}

extension View {
    func readableWidth() -> some View {
        modifier(ReadableWidth())
    }
}
