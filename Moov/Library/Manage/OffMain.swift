import Foundation

/// 片库的文件操作（`LibraryFiles`）都是同步阻塞的，统一从这里放到并发线程池执行，主线程不等磁盘。
enum OffMain {
    @concurrent static func run<T: Sendable>(_ work: @Sendable () throws -> T) async throws -> T {
        try work()
    }
}
