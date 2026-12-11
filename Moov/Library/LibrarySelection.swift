import Foundation

/// 片库多选的裁剪规则（PRD 4.3）。只比较路径，不访问文件系统。
enum LibrarySelection {
    /// 只留当前列表里能勾选的项（搜索词、目录内容变化后看不见的项不能被移动或删除），
    /// 再去掉祖先文件夹也被选中的项。
    static func pruned(_ selection: Set<URL>, selectable: Set<URL>) -> Set<URL> {
        Set(removingDescendants(Array(selection.intersection(selectable))))
    }

    /// 去掉祖先文件夹也在 `items` 里的项和重复项，其余保持原顺序。
    /// 同时处理文件夹和它里面的视频时只处理文件夹。先删、先移走文件夹后，里面那一项会因文件已不在而失败，计数也会重复。
    static func removingDescendants(_ items: [URL]) -> [URL] {
        let paths = items.map(normalizedPath)
        let selected = Set(paths)
        var seen: Set<String> = []
        return zip(items, paths).compactMap { item, path in
            !hasAncestor(path, in: selected) && seen.insert(path).inserted ? item : nil
        }
    }

    /// 去掉 `elements` 里位于 `removed` 某一项上、或在其中某个文件夹里的元素。
    /// 删除、改名后不等重新读取，先拿掉已不在原处的行，因为重新读取（搜索时要枚举全树）期间它们还能被点开。
    static func removing<Element>(_ removed: [URL], from elements: [Element], url: (Element) -> URL) -> [Element] {
        let removed = Set(removed.map(normalizedPath))
        return elements.filter { element in
            let path = normalizedPath(url(element))
            return !removed.contains(path) && !hasAncestor(path, in: removed)
        }
    }

    /// 全选时可能有上百项，只查每项自己的各级父路径，不两两比较。
    private static func hasAncestor(_ path: String, in paths: Set<String>) -> Bool {
        path.indices.contains { $0 != path.startIndex && path[$0] == "/" && paths.contains(String(path[..<$0])) }
    }

    private static func normalizedPath(_ url: URL) -> String {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
