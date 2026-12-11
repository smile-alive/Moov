import SwiftUI

/// 只有失败页的按钮接收触摸。
struct PlayerStatusLayer: View {
    let model: PlayerModel
    let onClose: () -> Void

    init(model: PlayerModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    var body: some View {
        ZStack {
            if case .failed(let failure) = model.phase {
                ContentUnavailableView {
                    Label("Can't Play Video", systemImage: "exclamationmark.triangle")
                } description: {
                    // 引擎的报错是英文技术细节，只进日志，不给用户看。
                    switch failure {
                    case .fileMissing: Text("The file has been moved or deleted.")
                    case .unplayable: Text("The file may be damaged or in an unsupported format.")
                    }
                } actions: {
                    // large 让按钮不矮于 44 pt，和解锁按钮一致。
                    Group {
                        // 文件不在了，重试注定失败。
                        if failure == .unplayable {
                            Button("Retry", action: retry).buttonStyle(.glassProminent)
                        }
                        Button("Close", action: onClose).buttonStyle(.glass)
                    }
                    .controlSize(.large)
                }
            } else if model.isWaiting, !model.transportShown {
                ProgressView()
                    .controlSize(.large)
                    .allowsHitTesting(false)
            }
        }
        .environment(\.colorScheme, .dark)
        // 进入失败页时给一次失败触感；重试后再失败会再震一次。
        .sensoryFeedback(.error, trigger: model.playbackFailures)
    }

    private func retry() {
        Task { await model.retry() }
    }
}
