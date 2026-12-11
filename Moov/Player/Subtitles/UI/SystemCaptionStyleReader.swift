import Combine
import SwiftUI

/// 读取系统字幕样式，并在用户去系统设置里改了之后自动刷新。
struct SystemCaptionStyleReader<Content: View>: View {
    @ViewBuilder let content: (SystemCaptionStyle) -> Content
    // 不在声明处读取，因为播放页每 0.1 秒重建一次这个 view，初始值表达式每次都会执行。
    @State private var style: SystemCaptionStyle?

    var body: some View {
        // 用 ZStack 包一层，style 还是 nil 时 onAppear 也能触发。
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
