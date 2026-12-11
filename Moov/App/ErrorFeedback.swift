import SwiftUI

extension View {
    /// 失败提示弹出时给一次失败触感。只在提示从无到有时触发：关闭提示（置 nil）、提示开着时换了文案都不震。
    func errorFeedback(for message: String?) -> some View {
        sensoryFeedback(.error, trigger: message) { old, new in old == nil && new != nil }
    }
}
