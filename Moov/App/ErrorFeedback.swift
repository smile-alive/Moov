import SwiftUI

extension View {
    func errorFeedback(for message: String?) -> some View {
        sensoryFeedback(.error, trigger: message) { old, new in old == nil && new != nil }
    }
}
