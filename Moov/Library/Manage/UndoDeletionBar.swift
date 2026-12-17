import SwiftUI

extension View {
    func undoDeletionBar(_ pending: PendingDeletion) -> some View {
        modifier(UndoDeletionBar(pending: pending))
    }
}

private struct UndoDeletionBar: ViewModifier {
    let pending: PendingDeletion

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                VStack {
                    if let batch = pending.batch {
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark")
                                .accessibilityHidden(true)
                            Text(verbatim: batch.message)
                                .lineLimit(1)
                            Spacer()
                            Button {
                                pending.undo()
                            } label: {
                                Text("Undo")
                                    .fontWeight(.semibold)
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(.rect)
                            }
                        }
                        .padding(.leading, 20)
                        .padding(.trailing, 8)
                        .padding(.vertical, 4)
                        .glassEffect(in: .capsule)
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.default, value: pending.batch?.id)
            }
    }
}
