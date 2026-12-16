import SwiftUI

/// 出现时滚回 `topItem`，之后随可见项更新它。
struct TopItemRestorer: ViewModifier {
    @Binding var topItem: URL?
    let visibleItems: Set<URL>
    let order: [URL]
    let proxy: ScrollViewProxy

    /// 恢复前先出现的是顶部几项，不能让它们覆盖要恢复的位置。
    @State private var restored = false

    func body(content: Content) -> some View {
        content
            .task {
                // 从播放页返回时视图还在原位，只有列表和网格互换后新出现的那个需要滚回去。
                guard !restored else { return }
                // 停在顶部时第一项上方还有「继续观看」，滚到第一项会把它推出屏幕。
                if let id = topItem, id != order.first {
                    await Task.yield()
                    // 列表不带动画跳过去时，导航栏的大标题不会收起，之后手动滚动也收不回去。
                    withAnimation { proxy.scrollTo(id, anchor: .top) }
                }
                restored = true
            }
            .onChange(of: visibleItems) {
                // 被另一种布局替换时各项都会报告不可见，不能把位置清掉。
                guard restored, let first = order.first(where: visibleItems.contains) else { return }
                topItem = first
            }
    }
}
