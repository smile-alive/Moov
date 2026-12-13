import Foundation

enum MoveDestination {
    enum Status: Equatable {
        case available
        case current
        case insideMovedFolder
    }

    static func status(of folder: URL, moving items: [URL], from source: URL?) -> Status {
        let path = normalizedPath(folder)
        if let source, normalizedPath(source) == path { return .current }
        let inside = items.map(normalizedPath).contains { path == $0 || path.hasPrefix($0 + "/") }
        return inside ? .insideMovedFolder : .available
    }

    /// 跨目录多选没有共同的当前位置。
    static func source(of items: [URL]) -> URL? {
        let parents = Set(items.map { normalizedPath($0.deletingLastPathComponent()) })
        return parents.count == 1 ? parents.first.map { URL(filePath: $0, directoryHint: .isDirectory) } : nil
    }

    private static func normalizedPath(_ url: URL) -> String {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
