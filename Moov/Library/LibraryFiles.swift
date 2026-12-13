import Foundation

enum LibraryFiles {
    /// 系统用根目录的 Inbox 接收文件，片库会隐藏这个目录。
    static let inboxName = "Inbox"

    // MARK: 浏览

    static func contents(
        of directory: URL, documents: URL = .documentsDirectory
    ) throws -> (folders: [URL], videos: [VideoFile]) {
        let isRoot = samePath(directory, documents)
        var folders: [URL] = []
        var videos: [VideoFile] = []
        for url in try children(of: directory) {
            if isDirectory(url) {
                if !(isRoot && url.lastPathComponent == inboxName) { folders.append(url) }
            } else if isVideo(url) {
                videos.append(VideoFile(url: url))
            }
        }
        func ascending(_ a: URL, _ b: URL) -> Bool {
            a.lastPathComponent.localizedStandardCompare(b.lastPathComponent) == .orderedAscending
        }
        return (folders.sorted(by: ascending), videos.sorted { ascending($0.url, $1.url) })
    }

    static func allVideos(under directory: URL, documents: URL = .documentsDirectory) throws -> [VideoFile] {
        let (folders, videos) = try contents(of: directory, documents: documents)
        return try videos + folders.flatMap { try allVideos(under: $0, documents: documents) }
    }

    static func videoCount(in folder: URL, documents: URL = .documentsDirectory) throws -> Int {
        try allVideos(under: folder, documents: documents).count
    }

    static func folderTree(
        under root: URL, documents: URL = .documentsDirectory
    ) throws -> [(url: URL, depth: Int)] {
        func walk(_ folder: URL, depth: Int) throws -> [(url: URL, depth: Int)] {
            try [(folder, depth)]
                + contents(of: folder, documents: documents).folders.flatMap { try walk($0, depth: depth + 1) }
        }
        return try walk(root, depth: 0)
    }

    // MARK: 命名

    static func validatedName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/"), !trimmed.hasPrefix(".") else { throw LibraryError.invalidName }
        return trimmed
    }

    static func uniqueName(
        _ stem: String, pathExtension: String = "", in directory: URL, documents: URL = .documentsDirectory
    ) -> String {
        let suffix = extensionSuffix(pathExtension)
        return freeStem(stem, in: directory, reserved: reservedNames(in: directory, documents: documents)) {
            [$0 + suffix]
        } + suffix
    }

    // MARK: 操作

    static func createFolder(named name: String, in directory: URL, documents: URL = .documentsDirectory) throws -> URL
    {
        let url = directory.appending(path: uniqueName(try validatedName(name), in: directory, documents: documents))
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }

    /// 仍有未选中的视频共用字幕时，字幕留在原处。
    static func subtitles(for video: URL, scope: [URL] = []) throws -> [URL] {
        try subtitles(
            for: video, among: files(in: video.deletingLastPathComponent()),
            scopePaths: Set(scope.map(canonicalPath)))
    }

    private static func subtitles(for video: URL, among siblings: [URL], scopePaths: Set<String>) -> [URL] {
        let directoryPath = canonicalPath(video.deletingLastPathComponent())
        let base = video.deletingPathExtension().lastPathComponent
        // 先按前缀筛选可能共用字幕的视频。判断归属仍要看整个目录。
        let others = siblings.filter { sibling in
            let stem = sibling.deletingPathExtension().lastPathComponent
            return (stem == base || stem.hasPrefix(base + ".") || base.hasPrefix(stem + "."))
                && isVideo(sibling) && sibling.lastPathComponent != video.lastPathComponent
                && !scopePaths.contains(directoryPath + "/" + sibling.lastPathComponent)
        }
        let shared = Set(others.flatMap { SubtitleMatcher.matches(for: $0, among: siblings).map(\.url) })
        return SubtitleMatcher.matches(for: video, among: siblings).map(\.url).filter { !shared.contains($0) }
    }

    /// 视频的 `newName` 不含扩展名。视频或字幕重名时整组拒绝改名。
    static func rename(_ url: URL, to newName: String, documents: URL = .documentsDirectory) throws -> FileMove {
        let name = try validatedName(newName)
        let directory = url.deletingLastPathComponent()
        let (oldStem, suffix) = stemAndSuffix(of: url)
        guard name != oldStem else { return FileMove(from: url, to: url) }

        let target = directory.appending(path: name + suffix)
        let moves =
            try [(from: url, to: target)]
            + (isVideo(url) ? subtitles(for: url) : []).map {
                (from: $0, to: directory.appending(path: subtitleName($0, from: oldStem, to: name)))
            }
        let reserved = reservedNames(in: directory, documents: documents)
        if let taken = moves.first(where: { exists($0.to) || reserved.contains($0.to.lastPathComponent) }) {
            throw LibraryError.nameTaken(taken.to)
        }
        try perform(moves)
        return FileMove(from: url, to: target)
    }

    /// 跳过已在目标目录的项。遇到重名时，`keepBoth` 给整组加同一序号，`fail` 取消整批移动。
    static func move(
        _ items: [URL], to destination: URL, onConflict policy: ConflictPolicy, documents: URL = .documentsDirectory
    ) throws -> [FileMove] {
        let groups = try plan(items, to: destination)
        let stems = assignedStems(groups, in: destination, documents: documents)
        let conflicting = conflicting(groups, stems: stems)
        if policy == .fail, !conflicting.isEmpty { throw LibraryError.conflict(conflicting) }

        var moves: [(from: URL, to: URL)] = []
        var result: [FileMove] = []
        for (group, stem) in zip(groups, stems) {
            let (oldStem, suffix) = stemAndSuffix(of: group.item)
            let target = destination.appending(path: stem + suffix)
            moves.append((group.item, target))
            moves += group.subtitles.map {
                ($0, destination.appending(path: subtitleName($0, from: oldStem, to: stem)))
            }
            result.append(FileMove(from: group.item, to: target))
        }
        try perform(moves)
        return result
    }

    /// 等待用户确认期间可能开始播放，执行文件操作前要重新检查。
    static func ensureNotPlaying(_ items: [URL], playing: URL?) throws {
        guard let playing else { return }
        let path = canonicalPath(playing)
        for item in items {
            let itemPath = canonicalPath(item)
            if path == itemPath || path.hasPrefix(itemPath + "/") { throw LibraryError.playing(playing) }
        }
    }

    typealias Counts = (videos: Int, subtitles: Int, folders: Int)

    /// 确认框打开期间文件数量可能改变。删除中途失败时，调用方需按磁盘现状清理播放记录。
    static func delete(_ items: [URL], confirmed: Counts? = nil) throws -> [URL] {
        // 先确定全部字幕归属，删除任一视频都可能改变匹配结果。
        let groups = try groups(items)
        if let confirmed, try counts(of: groups) != confirmed { throw LibraryError.changedSinceConfirmation }
        for group in groups {
            for url in [group.item] + group.subtitles { try FileManager.default.removeItem(at: url) }
        }
        return groups.map(\.item)
    }

    /// 文件夹内的字幕不计入确认框的字幕数。
    static func counts(for items: [URL]) throws -> Counts {
        try counts(of: groups(items))
    }

    private static func counts(of groups: [(item: URL, subtitles: [URL])]) throws -> Counts {
        var counts = (videos: 0, subtitles: 0, folders: 0)
        for group in groups {
            if isDirectory(group.item) {
                counts.folders += 1
                counts.videos += try videoCount(in: group.item)
            } else {
                counts.videos += 1
                counts.subtitles += group.subtitles.count
            }
        }
        return counts
    }

    // MARK: 导入

    /// 每次启动使用独立暂存目录，避免冷启动清理误删正在导入的文件。
    static let importStaging = URL.cachesDirectory.appending(
        path: "Importing/\(UUID().uuidString)", directoryHint: .isDirectory)

    /// 拷贝和进度回调会阻塞调用线程，需在后台执行。返回的 URL 与输入顺序一致。
    /// 整批拷完再移入片库，避免中断后留下残缺文件。失败或取消时尝试撤回本批副本。
    /// 语言偏好无法匹配重名后的 `zh.2`。要支持这类标签，需在 `language(forTag:)` 中去掉末尾序号。
    static func importFiles(
        _ urls: [URL], into directory: URL, documents: URL = .documentsDirectory,
        staging: URL = LibraryFiles.importStaging,
        progress: (Double) -> Void = { _ in }
    ) throws -> [URL] {
        let batch = staging.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: batch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: batch) }
        let staged = try stage(urls, in: batch, progress: progress)
        // 拷贝期间可能出现同名文件，完成后再分配名称。
        let names = try importNames(urls, into: directory, documents: documents)
        var placed: [URL] = []
        do {
            for (file, name) in zip(staged, names) {
                try Task.checkCancellation()
                let target = directory.appending(path: name)
                try FileManager.default.moveItem(at: file, to: target)
                placed.append(target)
            }
        } catch {
            for url in placed { try? FileManager.default.removeItem(at: url) }
            throw error
        }
        return placed
    }

    static func removeInterruptedImports(
        in parent: URL = LibraryFiles.importStaging.deletingLastPathComponent(),
        keeping current: URL = LibraryFiles.importStaging
    ) throws {
        guard exists(parent) else { return }
        for url in try FileManager.default.contentsOfDirectory(atPath: parent.path(percentEncoded: false))
            .map({ parent.appending(path: $0) }) where !samePath(url, current)
        {
            try FileManager.default.removeItem(at: url)
        }
    }

    private static func stage(_ urls: [URL], in batch: URL, progress: (Double) -> Void) throws -> [URL] {
        let sizes = try urls.map { url in
            try accessing(url) { try Int64(url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) }
        }
        let total = sizes.reduce(0, +)
        var reported = -1
        func report(_ bytes: Int64) {
            let percent = total > 0 ? Int(Double(min(bytes, total)) / Double(total) * 100) : 0
            guard percent > reported else { return }
            reported = percent
            progress(Double(percent) / 100)
        }

        var copied: Int64 = 0
        var staged: [URL] = []
        for (index, (source, size)) in zip(urls, sizes).enumerated() {
            try Task.checkCancellation()
            let target = batch.appending(path: String(index))
            try accessing(source) { try FileCopy.copy(source, to: target) { report(copied + min($0, size)) } }
            copied += size
            // clone 不回调进度，拷完一个文件补报一次。
            report(copied)
            staged.append(target)
        }
        try Task.checkCancellation()
        if reported < 100 { progress(1) }
        return staged
    }

    private static func accessing<T>(_ url: URL, _ body: () throws -> T) rethrows -> T {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try body()
    }

    private static func importNames(_ urls: [URL], into directory: URL, documents: URL) throws -> [String] {
        let isSubtitle = urls.map(SubtitleMatcher.isSubtitle)
        let stems = urls.map { $0.deletingPathExtension().lastPathComponent }
        var videoStems: [String] = []
        for index in urls.indices where !isSubtitle[index] && !videoStems.contains(stems[index]) {
            videoStems.append(stems[index])
        }
        // 同组视频和字幕共用序号。视频重名时，优先匹配同一源目录的字幕。
        var units: [(stem: String, members: [Int])] = []
        func join(_ index: Int, stem: String) -> Bool {
            let name = urls[index].lastPathComponent
            let folder = urls[index].deletingLastPathComponent()
            let open = units.indices.filter { unit in
                units[unit].stem == stem && !units[unit].members.contains { urls[$0].lastPathComponent == name }
            }
            let sameFolder = open.first { unit in
                units[unit].members.contains { samePath(urls[$0].deletingLastPathComponent(), folder) }
            }
            guard let unit = sameFolder ?? open.first else { return false }
            units[unit].members.append(index)
            return true
        }
        for index in urls.indices where !isSubtitle[index] {
            if !join(index, stem: stems[index]) { units.append((stems[index], [index])) }
        }
        for index in urls.indices where isSubtitle[index] {
            if let owner = videoStems.filter({ stems[index] == $0 || stems[index].hasPrefix($0 + ".") }).max(by: {
                $0.count < $1.count
            }) {
                _ = join(index, stem: owner)
            }
        }

        var reserved = reservedNames(in: directory, documents: documents)
        var names = [String?](repeating: nil, count: urls.count)
        for (stem, members) in units {
            func name(_ index: Int, stem newStem: String) -> String {
                isSubtitle[index]
                    ? SubtitleMatcher.renamedSubtitle(urls[index].lastPathComponent, from: stem, to: newStem)
                        ?? urls[index].lastPathComponent
                    : newStem + extensionSuffix(urls[index].pathExtension)
            }
            let newStem = freeStem(stem, in: directory, reserved: reserved) { candidate in
                members.map { name($0, stem: candidate) }
            }
            for index in members { names[index] = name(index, stem: newStem) }
            reserved.formUnion(members.map { name($0, stem: newStem) })
        }

        let directoryVideoStems = Set(
            try children(of: directory).filter(isVideo).map { $0.deletingPathExtension().lastPathComponent }
        )
        .union(videoStems)
        for index in urls.indices where names[index] == nil {
            let suffix = extensionSuffix(urls[index].pathExtension)
            var name = urls[index].lastPathComponent
            var number = 2
            // 若有 `Movie.2.mkv`，`Movie.2.srt` 就会匹配到它，必须跳过这个序号。
            while reserved.contains(name) || exists(directory.appending(path: name)) {
                let candidate = "\(stems[index]).\(number)"
                number += 1
                if !directoryVideoStems.contains(candidate) { name = candidate + suffix }
            }
            names[index] = name
            reserved.insert(name)
        }
        return names.map { name in
            guard let name else { preconditionFailure("上面三段应当给每个下标都分了名字") }
            return name
        }
    }

    static func moveFromInbox(_ url: URL, documents: URL = .documentsDirectory) throws -> URL {
        let target = documents.appending(
            path: uniqueName(
                url.deletingPathExtension().lastPathComponent, pathExtension: url.pathExtension, in: documents,
                documents: documents))
        try FileManager.default.moveItem(at: url, to: target)
        return target
    }

    // MARK: 内部

    private static func groups(_ items: [URL]) throws -> [(item: URL, subtitles: [URL])] {
        let items = LibrarySelection.removingDescendants(items)
        let scopePaths = Set(items.map(canonicalPath))
        var siblings: [URL: [URL]] = [:]
        var claimed: Set<URL> = []
        return try items.map { item in
            guard isVideo(item) else { return (item, []) }
            let directory = item.deletingLastPathComponent()
            let among = try siblings[directory] ?? files(in: directory)
            siblings[directory] = among
            let own = subtitles(for: item, among: among, scopePaths: scopePaths).filter { claimed.insert($0).inserted }
            return (item, own)
        }
    }

    private static func plan(_ items: [URL], to destination: URL) throws -> [(item: URL, subtitles: [URL])] {
        let target = canonicalPath(destination)
        for item in items where isDirectory(item) {
            let path = canonicalPath(item)
            if target == path || target.hasPrefix(path + "/") { throw LibraryError.moveIntoItself(item) }
        }
        return try groups(items.filter { !samePath($0.deletingLastPathComponent(), destination) })
    }

    /// 同一目录的同名视频要共用序号，才能继续共用字幕。
    private static func assignedStems(
        _ groups: [(item: URL, subtitles: [URL])], in destination: URL, documents: URL
    ) -> [String] {
        let keys = groups.map { group in
            isVideo(group.item)
                ? canonicalPath(group.item.deletingLastPathComponent()) + "/" + stemAndSuffix(of: group.item).stem
                : nil
        }
        var reserved = reservedNames(in: destination, documents: documents)
        var stemByKey: [String: String] = [:]
        return groups.indices.map { index in
            if let key = keys[index], let stem = stemByKey[key] { return stem }
            let unit =
                keys[index].map { key in groups.indices.filter { keys[$0] == key }.map { groups[$0] } } ?? [
                    groups[index]
                ]
            let stem = freeStem(stemAndSuffix(of: groups[index].item).stem, in: destination, reserved: reserved) {
                candidate in
                unit.flatMap { targetNames(of: $0, stem: candidate) }
            }
            reserved.formUnion(unit.flatMap { targetNames(of: $0, stem: stem) })
            if let key = keys[index] { stemByKey[key] = stem }
            return stem
        }
    }

    private static func conflicting(_ groups: [(item: URL, subtitles: [URL])], stems: [String]) -> [URL] {
        zip(groups, stems).filter { group, stem in stem != stemAndSuffix(of: group.item).stem }.map { $0.0.item }
    }

    private static func targetNames(of group: (item: URL, subtitles: [URL]), stem: String) -> [String] {
        let (oldStem, suffix) = stemAndSuffix(of: group.item)
        return [stem + suffix] + group.subtitles.map { subtitleName($0, from: oldStem, to: stem) }
    }

    private static func stemAndSuffix(of url: URL) -> (stem: String, suffix: String) {
        isVideo(url)
            ? (url.deletingPathExtension().lastPathComponent, extensionSuffix(url.pathExtension))
            : (url.lastPathComponent, "")
    }

    private static func subtitleName(_ subtitle: URL, from oldStem: String, to newStem: String) -> String {
        guard let name = SubtitleMatcher.renamedSubtitle(subtitle.lastPathComponent, from: oldStem, to: newStem) else {
            preconditionFailure("matcher 只返回 `视频名.` 开头的字幕")
        }
        return name
    }

    private static func reservedNames(in directory: URL, documents: URL) -> Set<String> {
        samePath(directory, documents) ? [inboxName] : []
    }

    private static func freeStem(
        _ stem: String, in directory: URL, reserved: Set<String>, names: (String) -> [String]
    ) -> String {
        var number = 1
        while true {
            let candidate = number == 1 ? stem : "\(stem) \(number)"
            if !names(candidate).contains(where: { reserved.contains($0) || exists(directory.appending(path: $0)) }) {
                return candidate
            }
            number += 1
        }
    }

    private static func perform(_ moves: [(from: URL, to: URL)]) throws {
        var done: [(from: URL, to: URL)] = []
        do {
            for move in moves {
                try FileManager.default.moveItem(at: move.from, to: move.to)
                done.append(move)
            }
        } catch {
            for move in done.reversed() { try? FileManager.default.moveItem(at: move.to, to: move.from) }
            throw error
        }
    }

    /// 字幕匹配按目录 URL 比较，拼接子路径时要保留调用方的路径形式。
    private static func children(of directory: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))
            .filter { !$0.hasPrefix(".") }
            .map { directory.appending(path: $0) }
    }

    /// 排除 `Movie.srt` 这类目录，避免随视频误删或移走整个文件夹。
    private static func files(in directory: URL) throws -> [URL] {
        try children(of: directory).filter { !isDirectory($0) }
    }

    private static func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &isDirectory)
            && isDirectory.boolValue
    }

    private static func isVideo(_ url: URL) -> Bool {
        VideoFile.isVideo(url) && !isDirectory(url)
    }

    private static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    private static func extensionSuffix(_ pathExtension: String) -> String {
        pathExtension.isEmpty ? "" : "." + pathExtension
    }

    private static func canonicalPath(_ url: URL) -> String {
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    private static func samePath(_ a: URL, _ b: URL) -> Bool {
        canonicalPath(a) == canonicalPath(b)
    }
}
