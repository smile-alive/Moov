import SwiftUI

extension View {
    /// 确认框要挂在发起删除的行或按钮上，否则气泡会指向列表顶部。
    func deletionConfirmation(
        _ deletion: Binding<DeletionRequest?>, anchor: URL?, onConfirm: @escaping (DeletionRequest) -> Void
    ) -> some View {
        let request = Binding<DeletionRequest?>(
            get: { deletion.wrappedValue.flatMap { $0.anchor == anchor ? $0 : nil } },
            set: { if $0 == nil, deletion.wrappedValue?.anchor == anchor { deletion.wrappedValue = nil } })
        return confirmationDialog(
            Text(verbatim: request.wrappedValue?.title() ?? ""), item: request, titleVisibility: .visible
        ) { request in
            Button("Delete", role: .destructive) { onConfirm(request) }
        } message: { request in
            Text(verbatim: request.message())
        }
    }
}
