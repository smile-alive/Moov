import SwiftUI

extension View {
    /// 删除确认框。挂在发起删除的那个视图上（行或工具栏按钮），气泡才指向它；挂在整个列表上会指到列表顶部。
    /// `anchor` 和请求里的 `anchor` 相同的那个视图负责弹出。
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
