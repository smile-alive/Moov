import SwiftUI

/// 点击按钮后系统会关闭弹窗，提交失败时需要恢复用户输入。
struct NamePromptModifier: ViewModifier {
    @Binding var prompt: NamePrompt?

    @State private var text = ""
    /// 弹窗显示后输入框可能不再接受初值，`text` 和 `shown` 要一起更新。
    @State private var shown: NamePrompt?
    @State private var retry: NamePrompt?

    func body(content: Content) -> some View {
        content
            .alert(
                shown.map { Text($0.title) } ?? Text(verbatim: ""),
                isPresented: Binding(
                    get: { shown != nil },
                    set: {
                        if !$0 {
                            shown = nil
                            presentRetry()
                        }
                    }),
                // 按钮动作可能晚于 `shown` 清空，`presenting` 会保留这次提交的数据。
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
            .errorFeedback(for: shown?.error)
            .onChange(of: prompt?.id) {
                retry = nil
                text = prompt?.text ?? ""
                shown = prompt
            }
            // Alert 的输入框忽略 selection 绑定。等 UIKit 放好光标后再全选。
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
                // 若弹窗还没关闭，等 `isPresented` 变为 false 再重试。
                if shown == nil { presentRetry() }
            }
        }
    }

    /// 关闭动画期间无法再弹出 Alert。SwiftUI 提供关闭完成回调后可取消这段延时。
    private func presentRetry() {
        guard let retry else { return }
        self.retry = nil
        Task {
            try? await Task.sleep(for: .milliseconds(600))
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
