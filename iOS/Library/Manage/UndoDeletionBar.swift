import SwiftUI

extension View {
    func undoDeletionBar(_ pending: PendingDeletion) -> some View {
        modifier(UndoDeletionBar(pending: pending))
    }
}

private struct UndoDeletionBar: ViewModifier {
    let pending: PendingDeletion

    @Environment(\.isRegularLayout) private var isRegularLayout
    @Environment(\.isSearching) private var isSearching

    @State private var isPortrait = false

    private var isDuoInnerPortrait: Bool {
        isPortrait && isRegularLayout && UIDevice.current.userInterfaceIdiom == .phone
    }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: Bool.self) {
                $0.size.height > $0.size.width
            } action: {
                isPortrait = $0
            }
            // iPhone Duo 搜索时，底部安全区不含键盘上方的搜索框，提示条放在底部会被盖住。
            .safeAreaInset(edge: .top) {
                bar(edge: .top, isShown: isSearching)
            }
            .safeAreaInset(edge: .bottom) {
                bar(edge: .bottom, isShown: !isSearching)
            }
    }

    private func bar(edge: Edge, isShown: Bool) -> some View {
        VStack {
            if isShown, let batch = pending.batch {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark")
                        .accessibilityHidden(true)
                    Text(verbatim: batch.message)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button {
                        pending.undo()
                    } label: {
                        Text("Undo")
                            .fontWeight(.semibold)
                            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                            .contentShape(.rect)
                    }
                }
                // 字号再大，一行只剩两三个字。
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
                .glassEffect()
                .padding(.horizontal)
                // Duo 内屏竖屏的底部安全区比搜索框顶边低 14pt。
                .padding(.bottom, edge == .bottom && isDuoInnerPortrait ? 30 : 8)
                .transition(.move(edge: edge).combined(with: .opacity))
            }
        }
        .animation(.libraryChange, value: pending.batch?.id)
        .animation(.default, value: isShown)
    }
}
