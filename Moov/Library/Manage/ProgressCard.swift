import SwiftUI

/// 片库上方的忙碌提示（导入、打开、删除），把系统 `ProgressView` 放在材质卡片里。
/// 知道进度时显示进度条和百分比；给了 `onCancel` 时下面有「取消」。
struct ProgressCard: View {
    let title: LocalizedStringResource
    var progress: Double?
    var onCancel: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            if let progress {
                ProgressView(value: progress) {
                    Text(title)
                } currentValueLabel: {
                    Text(progress, format: .percent.precision(.fractionLength(0)))
                }
            } else {
                ProgressView { Text(title) }
            }
            if let onCancel {
                // 卡片里的按钮是无边框样式，点击区域只有文字那么大；label 撑满卡片宽、至少 44pt 高。
                Button(role: .cancel, action: onCancel) {
                    Text("Cancel")
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
            }
        }
        .padding()
        // 进度条会占满给它的宽度，卡片不限宽就横跨整个屏幕。
        .frame(maxWidth: 280)
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
        .padding()
    }
}
