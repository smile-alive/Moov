import UIKit

/// 片库「导入」和「用 Moov 打开」的拷贝，把阻塞的拷贝放到主线程之外，进度交回主线程。
/// 期间申请后台时间，切到后台后拷贝还能跑一会儿；时间用完时取消拷贝，暂存的文件由 `LibraryFiles` 清掉，
/// 片库里不会留下不完整的视频。
@MainActor final class ImportRunner {
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid
    /// 后台时间用完、拷贝被系统中止，区别于用户取消。
    private var expired = false

    private init() {}

    /// `work` 在主线程之外执行，把收到的回报函数交给 `LibraryFiles.importFiles` 或 `IncomingFile.place`。
    /// 调用方的 Task 被取消时拷贝跟着取消，抛 `CancellationError`；后台时间用完时拷贝同样撤回，
    /// 抛 `LibraryError.importInterrupted`，调用方按普通错误提示用户再试一次。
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
        // 系统只持有这个闭包到任务结束，强引用不会循环。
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
