import Foundation

/// 当前目录的通知不包含子目录变化和文件写入完成事件。需要跟踪写入时改用 `NSFilePresenter`。
/// 事件在后台队列回调。去掉 `nonisolated` 能编译，但第一次目录变化就会因为不在主线程而崩溃。
nonisolated enum DirectoryEvents {
    static func stream(for directory: URL) -> AsyncStream<Void> {
        let descriptor = open(directory.path(percentEncoded: false), O_EVTONLY)
        guard descriptor >= 0 else { return AsyncStream { $0.finish() } }
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .rename, .delete], queue: .global(qos: .utility))
        source.setEventHandler { continuation.yield() }
        source.setCancelHandler { close(descriptor) }
        continuation.onTermination = { _ in source.cancel() }
        source.resume()
        return stream
    }
}
