import UIKit

@MainActor final class ImportRunner {
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid
    private var expired = false

    private init() {}

    /// 用户取消时抛 `CancellationError`，后台时间耗尽时抛 `LibraryError.importInterrupted`。
    static func run<T: Sendable>(
        onProgress: (Double) -> Void, _ work: @escaping @Sendable (_ report: (Double) -> Void) throws -> T
    ) async throws -> T {
        try await ImportRunner().perform(onProgress: onProgress, work)
    }

    private func perform<T: Sendable>(
        onProgress: (Double) -> Void, _ work: @escaping @Sendable (_ report: (Double) -> Void) throws -> T
    ) async throws -> T {
        let (stream, continuation) = AsyncStream.makeStream(of: Double.self, bufferingPolicy: .bufferingNewest(1))
        let copy = Task {
            defer { continuation.finish() }
            return try await OffMain.run { try work { continuation.yield($0) } }
        }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Import") {
            self.expired = true
            copy.cancel()
            self.endBackgroundTask()
        }
        defer { endBackgroundTask() }
        do {
            return try await withTaskCancellationHandler {
                for await value in stream { onProgress(value) }
                return try await copy.value
            } onCancel: {
                copy.cancel()
            }
        } catch is CancellationError where expired {
            throw LibraryError.importInterrupted
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}
