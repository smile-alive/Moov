import SwiftUI

extension View {
    /// iPhone Duo 会为竖排工具栏让出摄像头那一整条边。播放页不用系统工具栏，把这条边留给控件。
    /// 不用 `toolbarVerticalBehavior(.disabled)`：它会让整排顶栏下移到摄像头下方。
    @ViewBuilder func fillsVerticalBarArea() -> some View {
        if #available(iOS 27.1, *) { modifier(VerticalBarAreaFill()) } else { self }
    }
}

@available(iOS 27.1, *)
private struct VerticalBarAreaFill: ViewModifier {
    @Environment(\.toolbarVerticalEdge) private var barEdge

    func body(content: Content) -> some View {
        content.ignoresSafeArea(.container, edges: barEdge == nil ? [] : .horizontal)
    }
}
