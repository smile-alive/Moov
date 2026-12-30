import Foundation
import Testing

@testable import Moov

/// 工程默认把代码放在主 actor 上，漏写 `nonisolated` 或 `@concurrent` 时编译不报错，只在运行时卡顿或崩溃。
struct BackgroundWorkTests {
    @Test func offMainLeavesTheMainThread() async throws {
        MainActor.preconditionIsolated()
        #expect(try await OffMain.run { !Thread.isMainThread })
    }

    @Test(.timeLimit(.minutes(1))) func directoryEventsArriveFromTheBackgroundQueue() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        var events = DirectoryEvents.stream(for: directory).makeAsyncIterator()
        try Data().write(to: directory.appending(path: "Movie.mkv"))

        #expect(await events.next() != nil)
    }
}
