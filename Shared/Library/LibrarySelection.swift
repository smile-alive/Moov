import Foundation

nonisolated enum LibrarySelection {
    static func pruned(_ selection: Set<URL>, selectable: Set<URL>) -> Set<URL> {
        Set(removingDescendants(Array(selection.intersection(selectable))))
    }

    /// 选中文件夹后排除其子项，避免重复计数或操作已失效的路径。
    static func removingDescendants(_ items: [URL]) -> [URL] {
        let paths = items.map(normalizedPath)
        let selected = Set(paths)
        var seen: Set<String> = []
        return zip(items, paths).compactMap { item, path in
            !hasAncestor(path, in: selected) && seen.insert(path).inserted ? item : nil
        }
    }

    static func removing<Element>(_ removed: [URL], from elements: [Element], url: (Element) -> URL) -> [Element] {
        guard !removed.isEmpty else { return elements }
        let removed = Set(removed.map(normalizedPath))
        return elements.filter { element in
            let path = normalizedPath(url(element))
            return !removed.contains(path) && !hasAncestor(path, in: removed)
        }
    }

    private static func hasAncestor(_ path: String, in paths: Set<String>) -> Bool {
        path.indices.contains { $0 != path.startIndex && path[$0] == "/" && paths.contains(String(path[..<$0])) }
    }

    private static func normalizedPath(_ url: URL) -> String {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
