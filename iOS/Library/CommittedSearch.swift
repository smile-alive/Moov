import SwiftUI
import UIKit

extension View {
    /// 输入法上屏后才更新 query，打拼音时列表不会闪「无结果」。
    func committedSearchable(_ query: Binding<String>) -> some View {
        modifier(CommittedSearchable(query: query))
    }
}

private struct CommittedSearchable: ViewModifier {
    @Binding var query: String
    @State private var text = ""

    func body(content: Content) -> some View {
        content
            .searchable(text: $text)
            // 若搜索时收起导航栏，系统会在进入播放页时重新显示它。
            .searchPresentationToolbarBehavior(.avoidHidingContent)
            .onAppear { text = query }
            .onChange(of: text, commit)
            // 拼音按原样上屏时 text 不变，onChange 不会触发。
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidChangeNotification)) { _ in
                commit()
            }
            // 只回写清空。回写其他值会用旧值盖掉刚敲的字。
            .onChange(of: query) {
                if query.isEmpty { text = "" }
            }
    }

    private func commit() {
        if !UIResponder.isComposingText { query = text }
    }
}

extension UIResponder {
    private static weak var captured: UIResponder?

    /// SwiftUI 不暴露输入法状态，只能从第一响应者读 markedTextRange。
    fileprivate static var isComposingText: Bool {
        captured = nil
        UIApplication.shared.sendAction(#selector(captureFirstResponder), to: nil, from: nil, for: nil)
        defer { captured = nil }
        return (captured as? UITextInput)?.markedTextRange != nil
    }

    @objc private func captureFirstResponder() {
        UIResponder.captured = self
    }
}
