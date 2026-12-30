import SwiftUI

/// iPhone Duo 开合时片库在列表和网格之间互换。列表不支持 `scrollPosition`，网格首次出现时也不按它滚动，
/// 所以两边都由各项的可见性推出最上面一项，出现时再滚回去。
struct ScrollVisibilityTracker: ViewModifier {
    let id: URL
    @Binding var visibleItems: Set<URL>

    func body(content: Content) -> some View {
        content.onScrollVisibilityChange(threshold: 0.5) { isVisible in
            if isVisible {
                visibleItems.insert(id)
            } else {
                visibleItems.remove(id)
            }
        }
    }
}

extension View {
    /// 出现时滚回 `topItem`，之后随可见项更新它。
    func restoresTopItem(
        _ topItem: Binding<URL?>, visibleItems: Set<URL>, order: [URL], proxy: ScrollViewProxy
    ) -> some View {
        modifier(TopItemRestorer(topItem: topItem, visibleItems: visibleItems, order: order, proxy: proxy))
    }
}
