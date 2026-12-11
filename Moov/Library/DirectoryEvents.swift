import Foundation

/// 目录里有条目增删、改名时发出事件，从文件 App 或 Finder 拖入后片库据此自动刷新。
/// 缓冲只留最新一个：消费方处理期间到达的多个事件合并成一次。
/// shortcut: 只看这一层目录的条目变化，看不到子文件夹里的变化和大文件拷贝的写入进度（拷贝完成不会再触发）；
/// 要覆盖这些情况时改用 NSFilePresenter 或对子目录逐个监听。
enum DirectoryEvents {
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
