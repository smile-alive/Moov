import Foundation

/// 「移动到」页里一个文件夹能不能选（PRD 4.3）。只比较路径，不访问文件系统。
enum MoveDestination {
    enum Status: Equatable {
        case available
        /// 被移动项现在所在的文件夹。
        case current
        /// 被移动的文件夹自身或它的子孙。
        case insideMovedFolder
    }

    static func status(of folder: URL, moving items: [URL], from source: URL?) -> Status {
        let path = normalizedPath(folder)
        if let source, normalizedPath(source) == path { return .current }
        let inside = items.map(normalizedPath).contains { path == $0 || path.hasPrefix($0 + "/") }
        return inside ? .insideMovedFolder : .available
    }

    /// 被移动项共同的父目录；分散在不同目录（搜索结果多选）时为 nil，不标「当前位置」。
    static func source(of items: [URL]) -> URL? {
        let parents = Set(items.map { normalizedPath($0.deletingLastPathComponent()) })
        return parents.count == 1 ? parents.first.map { URL(filePath: $0, directoryHint: .isDirectory) } : nil
    }

    private static func normalizedPath(_ url: URL) -> String {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
