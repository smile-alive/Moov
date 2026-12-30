import Foundation

struct NamePrompt {
    /// 重试沿用同一 ID，以便识别已经失效的请求。
    let id = UUID()
    var title: LocalizedStringResource
    var message: LocalizedStringResource?
    var confirmLabel: LocalizedStringResource
    var text: String
    var error: String?
    var commit: @MainActor (String) async throws -> Void
}
