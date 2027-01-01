import SwiftUI

/// 列表不支持 `scrollPosition` 和 `onScrollTargetVisibilityChange`，只能由各行自己报告可见性。
struct ScrollVisibilityTracker: ViewModifier {
    let id: URL
    @Binding var visibleItems: Set<URL>

    func body(content: Content) -> some View {
        content
            .onScrollVisibilityChange(threshold: 0.5) { isVisible in
                if isVisible {
                    visibleItems.insert(id)
                } else {
                    visibleItems.remove(id)
                }
            }
            // 滚动动画快速经过的行会直接消失，不报告不可见。
            .onDisappear { visibleItems.remove(id) }
    }
}

extension View {
    /// iPhone Duo 开合时片库在列表和网格之间互换，转屏时网格的列数会变，都要回到原来最上面的那一项。
    func restoresTopItem(
        _ topItem: Binding<URL?>, visibleItems: Set<URL>, order: [URL], proxy: ScrollViewProxy, animation: Animation?
    ) -> some View {
        modifier(
            TopItemRestorer(
                topItem: topItem, visibleItems: visibleItems, order: order, proxy: proxy, animation: animation))
    }
}
