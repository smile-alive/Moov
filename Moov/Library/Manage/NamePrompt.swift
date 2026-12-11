import Foundation

/// 带输入框的 Alert（新建文件夹、重命名）。`commit` 抛错时 Alert 带着用户的输入和错误说明重新弹出。
struct NamePrompt {
    /// 失败重试拷贝的副本保留同一个 id，`NamePromptModifier` 靠它分辨还是不是同一次请求。
    let id = UUID()
    var title: LocalizedStringResource
    /// 输入框上方的说明，如创建位置、扩展名不变；出错时换成错误说明。
    var message: LocalizedStringResource?
    var confirmLabel: LocalizedStringResource
    var text: String
    var error: String?
    var commit: @MainActor (String) async throws -> Void
}
