import SwiftUI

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
                Button(role: .cancel, action: onCancel) {
                    Text("Cancel")
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
            }
        }
        .padding()
        .frame(maxWidth: 280)
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
        .padding()
    }
}
