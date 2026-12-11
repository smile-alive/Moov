import Foundation

/// 片库（`Documents`）里文件和文件夹的管理，规则见 PRD 4.3。
/// 视频和它名下的字幕（PRD 6.1）作为一组改名、移动、删除。任何操作都不覆盖已有文件。
enum LibraryFiles {
    /// 系统「用 App 打开」先把文件放进 `Documents/Inbox`，它不是用户的文件夹。
    /// 根目录里这个名字视为已占用，因为用户建出来的 Inbox 会被片库隐藏。
    static let inboxName = "Inbox"

    // MARK: 浏览

    /// 目录下的子文件夹和视频，跳过隐藏文件；`documents` 根目录下的 Inbox 不列出。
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

    /// 目录及其全部子文件夹里的视频（搜索用）。
    static func allVideos(under directory: URL, documents: URL = .documentsDirectory) throws -> [VideoFile] {
        let (folders, videos) = try contents(of: directory, documents: documents)
        return try videos + folders.flatMap { try allVideos(under: $0, documents: documents) }
    }

    /// 文件夹行显示的视频数量，含子文件夹。
    static func videoCount(in folder: URL, documents: URL = .documentsDirectory) throws -> Int {
        try allVideos(under: folder, documents: documents).count
    }

    /// 「移动到」页的目录树，按先序遍历，`root` 自身在最前，深度为 0。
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

    /// 去掉首尾空白后的名字；为空、含 "/" 或以 "." 开头（会变成隐藏文件）时抛 `LibraryError.invalidName`。
    static func validatedName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/"), !trimmed.hasPrefix(".") else { throw LibraryError.invalidName }
        return trimmed
    }

    /// 目录里还没被占用的名字：`名称`、`名称 2`、`名称 3`……扩展名不参与加序号。
    static func uniqueName(
        _ stem: String, pathExtension: String = "", in directory: URL, documents: URL = .documentsDirectory
    ) -> String {
        let suffix = extensionSuffix(pathExtension)
        return freeStem(stem, in: directory, reserved: reservedNames(in: directory, documents: documents)) {
            [$0 + suffix]
        } + suffix
    }

    // MARK: 操作

    /// 新建文件夹，重名时自动加序号。
    static func createFolder(named name: String, in directory: URL, documents: URL = .documentsDirectory) throws -> URL
    {
        let url = directory.appending(path: uniqueName(try validatedName(name), in: directory, documents: documents))
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }

    /// `video` 名下随它一起改名、移动、删除的字幕。字幕同时归同目录另一个视频、而那个视频不在 `scope`
    /// 里时（`Movie.srt` 被 `Movie.mkv` 和 `Movie.mp4` 共用），它留在原地，不算进来。
    static func subtitles(for video: URL, scope: [URL] = []) throws -> [URL] {
        try subtitles(
            for: video, among: children(of: video.deletingLastPathComponent()),
            scopePaths: Set(scope.map(canonicalPath)))
    }

    /// `siblings` 是视频所在目录的全部子项，`scopePaths` 是待操作项的 `canonicalPath`。
    /// 多选时每个视频都要查一遍，由调用方各算一次，不逐个读目录、解析 symlink。
    private static func subtitles(for video: URL, among siblings: [URL], scopePaths: Set<String>) -> [URL] {
        let directoryPath = canonicalPath(video.deletingLastPathComponent())
        let base = video.deletingPathExtension().lastPathComponent
        // 共用一个字幕的两个视频，名字都得是字幕名的开头，所以一方等于另一方或是它加 "." 的前缀。
        // 先按名字筛掉无关视频，免得对整个目录的每个视频都跑一遍 matcher。
        let others = siblings.filter { sibling in
            let stem = sibling.deletingPathExtension().lastPathComponent
            return (stem == base || stem.hasPrefix(base + ".") || base.hasPrefix(stem + "."))
                && isVideo(sibling) && sibling.lastPathComponent != video.lastPathComponent
                && !scopePaths.contains(directoryPath + "/" + sibling.lastPathComponent)
        }
        // 候选必须是整个目录，因为 matcher 要靠其他视频判断归属（`Movie.Part2.srt` 归 `Movie.Part2.mkv`）。
        let shared = Set(others.flatMap { SubtitleMatcher.matches(for: $0, among: siblings).map(\.url) })
        return SubtitleMatcher.matches(for: video, among: siblings).map(\.url).filter { !shared.contains($0) }
    }

    /// 视频只改主文件名（`newName` 不含扩展名，扩展名不变），名下字幕跟着改；文件夹直接改名为 `newName`。
    /// 任何目标名已被占用都抛 `LibraryError.nameTaken`，不覆盖、不加序号。名字没变时什么都不做。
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

    /// 把视频（连同字幕组）和文件夹移到 `destination`。已在 `destination` 里的项不动，也不出现在返回值里。
    /// 重名（含同一批内互相重名）时按 `policy` 处理：`.keepBoth` 整组改用同一个序号，
    /// `.fail` 抛 `LibraryError.conflict` 且什么都不动。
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

    /// 正在播放的视频（`playing`）本身或包含它的文件夹在 `items` 里时抛 `LibraryError.playing`（PRD 4.3）。
    /// 删除、移动、改名前在执行的那一刻调用，因为片库页的确认框可能在外部打开文件、推入播放页之后才被确认。
    static func ensureNotPlaying(_ items: [URL], playing: URL?) throws {
        guard let playing else { return }
        let path = canonicalPath(playing)
        for item in items {
            let itemPath = canonicalPath(item)
            if path == itemPath || path.hasPrefix(itemPath + "/") { throw LibraryError.playing(playing) }
        }
    }

    /// 永久删除：视频连同字幕组，文件夹连同全部内容。返回被删除的视频和文件夹。
    /// 中途失败时已删的项无法恢复，也不在返回值里；调用方按磁盘现状清理它们的播放记录。
    static func delete(_ items: [URL]) throws -> [URL] {
        // 先把字幕组全部算好再删，因为删掉一个视频会改变剩下字幕的归属。
        let groups = try groups(items)
        for group in groups {
            for url in [group.item] + group.subtitles { try FileManager.default.removeItem(at: url) }
        }
        return groups.map(\.item)
    }

    /// 确认框文案用的数量：视频（含所选文件夹内的）、会一起处理的字幕、所选文件夹。
    /// 文件夹内的字幕不单独计数，删文件夹时 PRD 只要求写明视频数量。
    static func counts(for items: [URL]) throws -> (videos: Int, subtitles: Int, folders: Int) {
        var counts = (videos: 0, subtitles: 0, folders: 0)
        for group in try groups(items) {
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

    /// 导入时的暂存目录，位于片库之外、和 Documents 同一个卷，文件 App 和片库都看不到。
    /// 每次启动建一个子目录，启动时的清理只删以前的，因为冷启动直接「用 Moov 打开」时清理和导入可能同时进行。
    static let importStaging = URL.cachesDirectory.appending(
        path: "Importing/\(UUID().uuidString)", directoryHint: .isDirectory)

    /// 把文档选择器给的文件复制进 `directory`，返回新位置，顺序同 `urls`。
    /// 视频重名时加序号，同批里归它的字幕（名字是 `视频名` 或 `视频名.*`，取最长的视频名）用同一个序号，
    /// 同名不同扩展名的视频一起编号。其余撞名的字幕编成 `名称.N`，纯数字 tag 不算语言，字幕仍归原来的视频。
    ///
    /// 整批先拷进 `staging` 下的临时目录，全部拷完才起名并移进 `directory`。进程中途被回收只会在暂存目录留下
    /// 片库不列出的文件（`removeInterruptedImports` 清理），不会在片库里留下截断的视频。
    /// `progress` 回报整批的已拷字节比例（0...1，单调不减，整数百分比变化时才回调，最后一次是 1），
    /// 在调用线程上同步执行。当前 Task 被取消时停止拷贝并抛 `CancellationError`。
    /// 失败或取消时删掉本批的临时文件和已移进片库的副本，源文件不动，抛出导致失败的那个错误。同步阻塞，不要在主线程调用。
    /// shortcut: 带语言 tag 的字幕撞名后 tag 变成 `zh.2`，语言偏好选不中它；有人反馈时让 `language(forTag:)` 去掉末尾的数字段。
    static func importFiles(
        _ urls: [URL], into directory: URL, documents: URL = .documentsDirectory,
        staging: URL = LibraryFiles.importStaging,
        progress: (Double) -> Void = { _ in }
    ) throws -> [URL] {
        let batch = staging.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: batch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: batch) }
        let staged = try stage(urls, in: batch, progress: progress)
        // 名字在拷完之后才算，因为大文件要拷几分钟，期间目标目录里可能多出同名文件。
        let names = try importNames(urls, into: directory, documents: documents)
        var placed: [URL] = []
        do {
            for (file, name) in zip(staged, names) {
                let target = directory.appending(path: name)
                // moveItem 在目标已存在时失败，不会覆盖。
                try FileManager.default.moveItem(at: file, to: target)
                placed.append(target)
            }
        } catch {
            for url in placed { try? FileManager.default.removeItem(at: url) }
            throw error
        }
        return placed
    }

    /// 删掉以前的启动留下的导入暂存（进程在导入中途被回收），本次启动的 `current` 不动。启动时调用。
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

    /// 把 `urls` 依次拷进 `batch`（文件名用序号，起名留到全部拷完），返回暂存位置，顺序同 `urls`。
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
            // 文件在拷贝期间变大时不超过事先读到的大小，进度才不会倒退。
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

    /// `importFiles` 的目标文件名，顺序同 `urls`。
    private static func importNames(_ urls: [URL], into directory: URL, documents: URL) throws -> [String] {
        let isSubtitle = urls.map(SubtitleMatcher.isSubtitle)
        let stems = urls.map { $0.deletingPathExtension().lastPathComponent }
        var videoStems: [String] = []
        for index in urls.indices where !isSubtitle[index] && !videoStems.contains(stems[index]) {
            videoStems.append(stems[index])
        }
        // 一组是同名视频和归它们的字幕。同一个文件名在一组里只出现一次：从不同文件夹选了两个 `Movie.mkv` 时，
        // 第二个另起一组拿下一个序号；多出来的同名字幕按单独导入处理。
        // 能加入的组有几个时先选有成员和它来自同一个源文件夹的那组，字幕才不会配给另一个文件夹的同名视频。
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
            // 跳过会被同名视频认领的序号：已有 `Movie.2.mkv` 时不用 `Movie.2.srt`。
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

    /// 把「用 App 打开」放进 `Documents/Inbox` 的文件移到 `documents` 根目录，重名加序号，返回新位置。
    static func moveFromInbox(_ url: URL, documents: URL = .documentsDirectory) throws -> URL {
        let target = documents.appending(
            path: uniqueName(
                url.deletingPathExtension().lastPathComponent, pathExtension: url.pathExtension, in: documents,
                documents: documents))
        try FileManager.default.moveItem(at: url, to: target)
        return target
    }

    // MARK: 内部

    /// 每个待操作项和随它处理的字幕。两个待操作视频共用的字幕只归第一个，免得处理两次。
    /// 所在文件夹也在 `items` 里的项随文件夹处理，不单独成组。
    private static func groups(_ items: [URL]) throws -> [(item: URL, subtitles: [URL])] {
        let items = LibrarySelection.removingDescendants(items)
        let scopePaths = Set(items.map(canonicalPath))
        var siblings: [URL: [URL]] = [:]
        var claimed: Set<URL> = []
        return try items.map { item in
            guard isVideo(item) else { return (item, []) }
            let directory = item.deletingLastPathComponent()
            let among = try siblings[directory] ?? children(of: directory)
            siblings[directory] = among
            let own = subtitles(for: item, among: among, scopePaths: scopePaths).filter { claimed.insert($0).inserted }
            return (item, own)
        }
    }

    /// 校验移动目标并去掉已在目标里的项。
    private static func plan(_ items: [URL], to destination: URL) throws -> [(item: URL, subtitles: [URL])] {
        let target = canonicalPath(destination)
        for item in items where isDirectory(item) {
            let path = canonicalPath(item)
            if target == path || target.hasPrefix(path + "/") { throw LibraryError.moveIntoItself(item) }
        }
        return try groups(items.filter { !samePath($0.deletingLastPathComponent(), destination) })
    }

    /// 每组在 `destination` 里的主文件名，和 `groups` 一一对应。磁盘上已有的、本批前面已分出去的名字都算占用。
    /// 同一源目录里主文件名相同的视频（`Movie.mkv` 和 `Movie.mp4` 共用 `Movie.srt`）用同一个序号，字幕才仍归它们。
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

    /// 没能保留原名、要加序号的组。
    private static func conflicting(_ groups: [(item: URL, subtitles: [URL])], stems: [String]) -> [URL] {
        zip(groups, stems).filter { group, stem in stem != stemAndSuffix(of: group.item).stem }.map { $0.0.item }
    }

    /// 整组以 `stem` 为名时占用的文件名。
    private static func targetNames(of group: (item: URL, subtitles: [URL]), stem: String) -> [String] {
        let (oldStem, suffix) = stemAndSuffix(of: group.item)
        return [stem + suffix] + group.subtitles.map { subtitleName($0, from: oldStem, to: stem) }
    }

    /// 视频的主文件名和 ".扩展名"；文件夹整个名字都是主文件名（`My.Folder` 不拆）。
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

    /// 目录里磁盘之外也不能用的名字：根目录的 Inbox。
    private static func reservedNames(in directory: URL, documents: URL) -> Set<String> {
        samePath(directory, documents) ? [inboxName] : []
    }

    /// 第一个让 `names` 全部空闲（磁盘上不存在且不在 `reserved` 里）的 `stem`、`stem 2`、`stem 3`……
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

    /// 依次移动；中途失败时把已移动的按相反顺序移回去，再抛出原来的错误。
    private static func perform(_ moves: [(from: URL, to: URL)]) throws {
        var done: [(from: URL, to: URL)] = []
        do {
            for move in moves {
                // moveItem 在目标已存在时失败，不会覆盖。
                try FileManager.default.moveItem(at: move.from, to: move.to)
                done.append(move)
            }
        } catch {
            // 回滚尽力而为，要交给调用方的是导致失败的那个错误。
            for move in done.reversed() { try? FileManager.default.moveItem(at: move.to, to: move.from) }
            throw error
        }
    }

    /// 跳过隐藏文件。子项 URL 由 `directory` 拼出，和调用方传入的路径形式一致，matcher 才认得出同目录。
    private static func children(of directory: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))
            .filter { !$0.hasPrefix(".") }
            .map { directory.appending(path: $0) }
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

    /// 比较路径前解析 symlink（`/var` 与 `/private/var`）并去掉尾部斜杠。
    private static func canonicalPath(_ url: URL) -> String {
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    private static func samePath(_ a: URL, _ b: URL) -> Bool {
        canonicalPath(a) == canonicalPath(b)
    }
}
