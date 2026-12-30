import Foundation

nonisolated enum IncomingFile {
    enum Location: Equatable {
        case inbox
        case library
        case external
    }

    static func location(of url: URL, documents: URL = .documentsDirectory) -> Location {
        let path = PlaybackStore.relativePath(for: url, documents: documents)
        if path.hasPrefix("/") { return .external }
        return path.hasPrefix(LibraryFiles.inboxName + "/") ? .inbox : .library
    }

    /// 按文件名和大小复用片库副本，保留续播进度。只比大小，内容不同的同名同大小文件会被当成一个，真遇到时改成逐字节比较。
    /// 只有从外部复制时才回报进度并响应取消。
    static func place(
        _ url: URL, documents: URL = .documentsDirectory, progress: (Double) -> Void = { _ in }
    ) throws -> URL {
        let origin = location(of: url, documents: documents)
        if origin != .library, let existing = sameFile(as: url, in: documents) {
            if origin == .inbox { try FileManager.default.removeItem(at: url) }
            return existing
        }
        switch origin {
        case .inbox: return try LibraryFiles.moveFromInbox(url, documents: documents)
        case .library: return url
        case .external:
            return try LibraryFiles.importFiles([url], into: documents, documents: documents, progress: progress)[0]
        }
    }

    private static func sameFile(as url: URL, in documents: URL) -> URL? {
        let existing = documents.appending(path: url.lastPathComponent)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            let values = try? existing.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
            values.isRegularFile == true, values.fileSize == size
        else { return nil }
        return existing
    }

    /// 只清理系统放入 Inbox 的副本，其他路径指向用户的原件。
    static func discardRejected(_ url: URL, documents: URL = .documentsDirectory) throws {
        guard location(of: url, documents: documents) == .inbox else { return }
        try FileManager.default.removeItem(at: url)
    }
}
