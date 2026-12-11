import Foundation

/// 片库列表里的一个视频和它在后台读好的文件属性，主线程上不再做文件系统调用。
struct LibraryVideo: Identifiable, Hashable {
    let file: VideoFile
    /// 播放记录的 key（`PlaybackStore.relativePath(for:)`）。
    let relativePath: String
    /// 「添加时间」排序用的文件进入所在文件夹的时间。移动不改创建日期，所以创建日期只作后备。
    let added: Date
    /// 缩略图和媒体信息的缓存 key，文件改动后随之变化。
    let cacheKey: String
    /// 字节，长按预览显示。
    var size: Int64 = 0

    var id: URL { file.url }

    /// 搜索结果所在的子文件夹，相对 `directory`，如 "Films/2024"；直接在 `directory` 下时为 nil。
    static func subfolderPath(of file: URL, in directory: URL) -> String? {
        let parent = file.deletingLastPathComponent().standardizedFileURL.path(percentEncoded: false)
        var base = directory.standardizedFileURL.path(percentEncoded: false)
        if !base.hasSuffix("/") { base += "/" }
        guard parent.hasPrefix(base) else { return nil }
        let rest = parent.dropFirst(base.count).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return rest.isEmpty ? nil : rest
    }
}

extension LibraryVideo {
    /// 读取文件属性，会访问文件系统，不要在主线程调用。
    init(file: VideoFile, documents: URL = .documentsDirectory) throws {
        let values = try file.url.resourceValues(
            forKeys: [.fileSizeKey, .contentModificationDateKey, .addedToDirectoryDateKey, .creationDateKey])
        let relativePath = PlaybackStore.relativePath(for: file.url, documents: documents)
        self.init(
            file: file,
            relativePath: relativePath,
            added: values.addedToDirectoryDate ?? values.creationDate ?? .distantPast,
            cacheKey: MediaCache.key(
                relativePath: relativePath, size: values.fileSize ?? 0,
                modified: values.contentModificationDate ?? .distantPast),
            size: Int64(values.fileSize ?? 0))
    }

    /// 文件的大小或修改时间已和读取属性时不同（还在拷贝或被改写），文件不在了也算。会访问文件系统，不要在主线程调用。
    func fileChanged() -> Bool {
        // 新建 URL，因为同一个 URL 对象会缓存之前读到的属性值。
        let url = URL(filePath: file.url.path(percentEncoded: false))
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else {
            return true
        }
        return cacheKey
            != MediaCache.key(
                relativePath: relativePath, size: values.fileSize ?? 0,
                modified: values.contentModificationDate ?? .distantPast)
    }
}
