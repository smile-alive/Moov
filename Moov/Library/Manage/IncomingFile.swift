import Foundation

/// 分享面板、AirDrop、文件 App「用 Moov 打开」送来的文件（PRD 4.1）。
enum IncomingFile {
    enum Location: Equatable {
        /// 系统复制进 `Documents/Inbox` 的副本。
        case inbox
        /// 已经在片库里，就地打开。
        case library
        /// 片库之外的文件（就地打开送来的原始 URL），在 security scope 内复制进片库根目录。
        case external
    }

    static func location(of url: URL, documents: URL = .documentsDirectory) -> Location {
        // 播放记录的 key 在片库之外是完整路径，和这里的判断同一套规则（含 /var 与 /private/var）。
        let path = PlaybackStore.relativePath(for: url, documents: documents)
        if path.hasPrefix("/") { return .external }
        return path.hasPrefix(LibraryFiles.inboxName + "/") ? .inbox : .library
    }

    /// 把文件放进片库根目录并返回它在片库里的位置。根目录已有同名、同大小的文件时视为同一个文件，
    /// 直接返回它并删掉 Inbox 里的副本，避免重复「用 Moov 打开」同一个视频时多复制一份、分散续播进度。
    /// 大小不同才按重名规则加序号。片库外的文件要真的复制，`progress` 和取消同 `LibraryFiles.importFiles`；
    /// 其余情况不回调。同步阻塞，不要在主线程调用。
    /// shortcut: 只比大小不比内容，同名同大小的不同文件会打开已有那份；有人遇到时再加 `contentsEqual`（大文件要读完两份）。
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

    /// 根目录里和 `url` 同名、同大小的普通文件。片库外的文件要在 security scope 内才读得到大小。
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

    /// 不支持的文件被拒绝时删掉系统放进 Inbox 的副本，因为片库隐藏了 Inbox，留下的副本用户看不到也删不掉。
    /// 片库里和片库外的是用户的原文件，不动。同步阻塞，不要在主线程调用。
    static func discardRejected(_ url: URL, documents: URL = .documentsDirectory) throws {
        guard location(of: url, documents: documents) == .inbox else { return }
        try FileManager.default.removeItem(at: url)
    }
}
