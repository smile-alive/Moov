import SwiftUI

/// 显示 `NamePrompt`。Alert 点任何按钮都会关闭，所以输入放在 Alert 之外，失败后带着它重新弹出。
struct NamePromptModifier: ViewModifier {
    /// 从弹出到 commit 成功或用户取消都保持非 nil，失败重试期间也是。调用方把它置 nil（如播放页盖住片库）
    /// 就同时关掉 Alert 和等待中的重试。
    @Binding var prompt: NamePrompt?

    @State private var text = ""
    /// 正在显示的 Alert。和 `text` 在同一次更新里赋值，因为 Alert 弹出后再改 `text`，输入框不一定跟着变。
    @State private var shown: NamePrompt?
    /// commit 失败后等待重新弹出的 prompt。
    @State private var retry: NamePrompt?

    func body(content: Content) -> some View {
        content
            .alert(
                shown.map { Text($0.title) } ?? Text(verbatim: ""),
                isPresented: Binding(get: { shown != nil }, set: { if !$0 { shown = nil; presentRetry() } }),
                // presenting 让 Alert 在关闭过程中仍拿着这份数据，因为按钮的 action 可能在 shown 置 nil 之后才执行。
                presenting: shown
            ) { current in
                TextField(text: $text) { Text(current.title) }
                    .autocorrectionDisabled()
                Button("Cancel", role: .cancel) {
                    if prompt?.id == current.id { prompt = nil }
                }
                Button(current.confirmLabel) { submit(current) }
            } message: { current in
                if let error = current.error {
                    Text(error)
                } else if let message = current.message {
                    Text(message)
                }
            }
            // 提交失败后带着错误说明重新弹出的那一刻震；首次弹出没有错误说明，不震。
            .errorFeedback(for: shown?.error)
            .onChange(of: prompt?.id) {
                retry = nil
                text = prompt?.text ?? ""
                shown = prompt
            }
            // PRD 4.3 要求预填后选中名字（输入框里只有不含扩展名的部分）。Alert 里的输入框不响应 TextField 的
            // selection 绑定，所以在它开始编辑时直接让 UIKit 全选；推到下一轮，免得被 UIKit 放光标的动作覆盖。
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
                guard shown != nil, let field = note.object as? UITextField else { return }
                Task { field.selectAll(nil) }
            }
    }

    private func submit(_ current: NamePrompt) {
        let name = text
        Task {
            do {
                try await current.commit(name)
                if prompt?.id == current.id { prompt = nil }
            } catch {
                guard prompt?.id == current.id else { return }
                var retry = current
                retry.text = name
                retry.error = error.localizedDescription
                self.retry = retry
                // Alert 关闭可能晚于这里，那时由 isPresented 的 setter 接着弹出。
                if shown == nil { presentRetry() }
            }
        }
    }

    /// 上一个 Alert 的关闭动画结束前再弹，新的 Alert 不会出现，所以等一会儿。
    /// shortcut: 等待时长按系统 Alert 关闭动画（约 0.4 秒）估计，SwiftUI 没有 Alert 关闭完成的回调；有了就改用回调。
    private func presentRetry() {
        guard let retry else { return }
        self.retry = nil
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            // 等待期间调用方把 prompt 清掉或换成了别的（如播放页盖住片库），这次重试作废。
            guard prompt?.id == retry.id else { return }
            text = retry.text
            shown = retry
        }
    }
}

extension View {
    func namePrompt(_ prompt: Binding<NamePrompt?>) -> some View {
        modifier(NamePromptModifier(prompt: prompt))
    }
}
