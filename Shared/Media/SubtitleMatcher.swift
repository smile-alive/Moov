import Foundation

nonisolated enum SubtitleMatcher {
    static let extensions: Set<String> = ["srt", "ass", "ssa", "vtt", "sup"]

    static func isSubtitle(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }

    struct Match: Equatable {
        let url: URL
        let tag: String?
        /// 原视频移走后，`Movie.mp4` 仍可使用 `Movie.mkv.srt`。
        var isAdopted = false
    }

    static func matches(for video: URL, among candidates: [URL]) -> [Match] {
        let base = video.deletingPathExtension().lastPathComponent
        let videoDirectory = video.deletingLastPathComponent().standardizedFileURL
        let siblings = candidates.filter { $0.deletingLastPathComponent().standardizedFileURL == videoDirectory }
        let others = rivals(of: video, among: siblings)
        let ownExtension = video.pathExtension.lowercased()

        return siblings.compactMap { candidate in
            guard isSubtitle(candidate) else { return nil }

            let stem = candidate.deletingPathExtension().lastPathComponent
            if stem == base { return Match(url: candidate, tag: nil) }
            guard stem.hasPrefix(base + "."),
                !others.longerNames.contains(where: { stem == $0 || stem.hasPrefix($0 + ".") })
            else { return nil }
            var tag = stem.dropFirst(base.count + 1)
            // `Movie.mkv.zh.srt` 中的 `mkv` 指定视频扩展名，只有 `zh` 是语言标签。
            let head = tag.prefix { $0 != "." }
            let headExtension = head.lowercased()
            let isOwn = headExtension == ownExtension
            if !isOwn, others.twinExtensions.contains(headExtension) { return nil }
            var isAdopted = false
            if isOwn || VideoFile.extensions.contains(headExtension) {
                isAdopted = !isOwn
                if tag.count == head.count { return Match(url: candidate, tag: nil, isAdopted: isAdopted) }
                tag = tag.dropFirst(head.count + 1)
            }
            return tag.isEmpty ? nil : Match(url: candidate, tag: String(tag), isAdopted: isAdopted)
        }
        .sorted { $0.url.lastPathComponent < $1.url.lastPathComponent }
    }

    private static func rivals(
        of video: URL, among siblings: [URL]
    ) -> (longerNames: [String], twinExtensions: [String]) {
        let base = video.deletingPathExtension().lastPathComponent
        let others = siblings.filter {
            VideoFile.isVideo($0)
                && $0.lastPathComponent != video.lastPathComponent
        }
        return (
            others.map { $0.deletingPathExtension().lastPathComponent }.filter { $0.hasPrefix(base + ".") },
            others.filter { $0.deletingPathExtension().lastPathComponent == base }.map { $0.pathExtension.lowercased() }
        )
    }

    /// 引擎会把 `sc` 当成撒丁语。中文发布标签要转换成语言代码，纯数字只是导入序号。
    static func language(forTag tag: String?) -> String? {
        switch tag?.lowercased() {
        case "chs", "sc", "gb", "zh-cn": "zh-Hans"
        case "cht", "tc", "big5", "zh-tw": "zh-Hant"
        case let number? where number.allSatisfy(\.isNumber): nil
        default: tag
        }
    }

    static func renamedSubtitle(_ fileName: String, from oldStem: String, to newStem: String) -> String? {
        fileName.hasPrefix(oldStem + ".") ? newStem + fileName.dropFirst(oldStem.count) : nil
    }

    static func importDestination(for source: URL, video: URL) throws -> URL {
        let directory = video.deletingLastPathComponent()
        let ext = source.pathExtension.lowercased()
        let fileManager = FileManager.default
        let siblings = try files(in: directory, options: [])
        if let match = uniqueByContent(matches(for: video, among: siblings))
            .first(where: {
                fileManager.contentsEqual(
                    atPath: source.path(percentEncoded: false), andPath: $0.url.path(percentEncoded: false))
            })
        {
            return match.url
        }
        let others = rivals(of: video, among: siblings)
        // 同名视频用完整文件名区分字幕，除非这个名字已匹配到另一个视频。
        let fullName = video.lastPathComponent
        let base =
            others.twinExtensions.isEmpty || others.longerNames.contains(fullName)
            ? video.deletingPathExtension().lastPathComponent : fullName
        var number = 1
        while true {
            let name = number == 1 ? base : "\(base).\(number)"
            let candidate = directory.appending(path: "\(name).\(ext)")
            if !others.longerNames.contains(name),
                !fileManager.fileExists(atPath: candidate.path(percentEncoded: false))
            {
                return candidate
            }
            number += 1
        }
    }

    static func matches(for video: URL) throws -> [Match] {
        let siblings = try files(in: video.deletingLastPathComponent(), options: [.skipsHiddenFiles])
        return uniqueByContent(matches(for: video, among: siblings))
    }

    /// 只按扩展名匹配会把 `Movie.srt` 目录也当成字幕。
    private static func files(
        in directory: URL, options: FileManager.DirectoryEnumerationOptions
    ) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: options
        )
        .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true }
    }

    /// 播放记录按文件名恢复字幕。去重时优先保留原配字幕，缺少语言时沿用副本的标签。
    private static func uniqueByContent(_ matches: [Match]) -> [Match] {
        func order(_ match: Match) -> (Int, String) {
            ((match.isAdopted ? 2 : 0) + (language(forTag: match.tag) == nil ? 1 : 0), match.url.lastPathComponent)
        }
        // 播放页在主线程比较文件内容。若大体积 `.sup` 拖慢加载，改在后台比较。
        return matches.compactMap { match in
            let copies = matches.filter {
                $0.url != match.url
                    && FileManager.default.contentsEqual(
                        atPath: $0.url.path(percentEncoded: false), andPath: match.url.path(percentEncoded: false))
            }
            if copies.contains(where: { order($0) < order(match) }) { return nil }
            guard language(forTag: match.tag) == nil,
                let tag = copies.first(where: { language(forTag: $0.tag) != nil })?.tag
            else { return match }
            return Match(url: match.url, tag: tag, isAdopted: match.isAdopted)
        }
    }
}
