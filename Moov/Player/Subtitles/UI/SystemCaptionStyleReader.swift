import SwiftUI

struct SystemCaptionStyleReader<Content: View>: View {
    @ViewBuilder let content: (SystemCaptionStyle) -> Content
    // 视图每 0.1 秒重建一次，在声明处读取会反复查询系统设置。
    @State private var style: SystemCaptionStyle?

    var body: some View {
        // 样式尚未加载时也需要容器触发 `task`。
        ZStack {
            if let style { content(style) }
        }
        .task {
            style = .current()
            for await _ in NotificationCenter.default.notifications(named: SystemCaptionStyle.changedNotification) {
                style = .current()
            }
        }
    }
}
