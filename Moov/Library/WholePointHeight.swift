import SwiftUI

/// 把内容高度向上取整到整点。多行文字的高度会带半个像素，List 里排在它后面的行跟着错位，
/// 行与行之间露出 1 px 底色。
private struct WholePointHeight: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        var size = content.sizeThatFits(proposal)
        size.height = size.height.rounded(.up)
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

extension View {
    func wholePointHeight() -> some View {
        WholePointHeight { self }
    }
}
