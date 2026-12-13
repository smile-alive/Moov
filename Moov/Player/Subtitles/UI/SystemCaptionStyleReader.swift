import Combine
import SwiftUI

struct SystemCaptionStyleReader<Content: View>: View {
    @ViewBuilder let content: (SystemCaptionStyle) -> Content
    // 视图每 0.1 秒重建一次，在声明处读取会反复查询系统设置。
    @State private var style: SystemCaptionStyle?

    var body: some View {
        // 样式尚未加载时也需要容器触发 `onAppear`。
        ZStack {
            if let style { content(style) }
        }
        .onAppear { style = .current() }
        // 通知可能从后台线程发出。
        .onReceive(
            NotificationCenter.default.publisher(for: SystemCaptionStyle.changedNotification).receive(on: RunLoop.main)
        ) { _ in
            style = SystemCaptionStyle.current()
        }
    }
}
