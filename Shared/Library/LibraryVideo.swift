import CryptoKit
import Foundation

nonisolated struct LibraryVideo: Identifiable, Hashable {
    let file: VideoFile
    let relativePath: String
    /// 移动不会改变创建日期，优先用文件进入当前目录的时间。
    let added: Date
    let cacheKey: String
    var size: Int64 = 0

    var id: URL { file.url }

    /// `MediaInfo` 格式或缩略图的取法变化时递增版本号，引擎升级后能打开以前打不开的文件时也要递增，
    /// 因为解析失败也会缓存。若批量移动后重复取帧影响性能，改用卷和文件编号代替路径。
    static func cacheKey(relativePath: String, size: Int, modified: Date) -> String {
        let source = "4\n\(relativePath)\n\(size)\n\(modified.timeIntervalSince1970)"
        return SHA256.hash(data: Data(source.utf8)).map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
    }

    static func subfolderPath(of file: URL, in directory: URL) -> String? {
        let parent = file.deletingLastPathComponent().standardizedFileURL.path(percentEncoded: false)
        var base = directory.standardizedFileURL.path(percentEncoded: false)
        if !base.hasSuffix("/") { base += "/" }
        guard parent.hasPrefix(base) else { return nil }
        let rest = parent.dropFirst(base.count).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return rest.isEmpty ? nil : rest
    }
}

nonisolated extension LibraryVideo {
    init(file: VideoFile, documents: URL = .documentsDirectory) throws {
        let values = try file.url.resourceValues(
            forKeys: [.fileSizeKey, .contentModificationDateKey, .addedToDirectoryDateKey, .creationDateKey])
        let relativePath = PlaybackStore.relativePath(for: file.url, documents: documents)
        self.init(
            file: file,
            relativePath: relativePath,
            added: values.addedToDirectoryDate ?? values.creationDate ?? .distantPast,
            cacheKey: Self.cacheKey(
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
            != Self.cacheKey(
                relativePath: relativePath, size: values.fileSize ?? 0,
                modified: values.contentModificationDate ?? .distantPast)
    }
}
