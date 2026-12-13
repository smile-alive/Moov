import SwiftUI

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
                    switch failure {
                    case .fileMissing: Text("The file has been moved or deleted.")
                    case .unplayable: Text("The file may be damaged or in an unsupported format.")
                    }
                } actions: {
                    Group {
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
        .sensoryFeedback(.error, trigger: model.playbackFailures)
    }

    private func retry() {
        Task { await model.retry() }
    }
}
