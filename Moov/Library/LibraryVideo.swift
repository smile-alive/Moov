import Foundation

struct LibraryVideo: Identifiable, Hashable {
    let file: VideoFile
    let relativePath: String
    /// 移动不会改变创建日期，优先用文件进入当前目录的时间。
    let added: Date
    let cacheKey: String
    var size: Int64 = 0

    var id: URL { file.url }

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

    /// 同步读盘，文件消失也算变化。
    func fileChanged() -> Bool {
        // 重新构造 URL，绕过已缓存的文件属性。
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
