import SwiftUI

/// 出现时和宽度变化后滚回 `topItem`，其余时候随可见项更新它。
struct TopItemRestorer: ViewModifier {
    @Binding var topItem: URL?
    let visibleItems: Set<URL>
    let order: [URL]
    let proxy: ScrollViewProxy
    let animation: Animation?

    @State private var width: CGFloat?
    /// 滚回原位之后才等于 `width`。在那之前可见项来自重新排版和途经的行，不代表用户滚到了别处。
    @State private var settledWidth: CGFloat?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            .task(id: width) {
                // 从播放页返回时也会执行，宽度没变说明视图还在原位。
                guard let width, width != settledWidth else { return }
                settledWidth = nil
                // 停在顶部时第一项上方还有「继续观看」，滚到第一项会把它推出屏幕。
                if let topItem, topItem != order.first {
                    await Task.yield()
                    withAnimation(animation) { proxy.scrollTo(topItem, anchor: .top) }
                    // 列表不报告滚动阶段，只能按时长等滚动结束，动画实测约 0.35 秒。
                    guard (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
                }
                settledWidth = width
            }
            .onChange(of: visibleItems) {
                guard let width, width == settledWidth, let first = order.first(where: visibleItems.contains) else {
                    return
                }
                topItem = first
            }
    }
}
