import Foundation

/// 按文件名找出属于某个视频的字幕，规则见 PRD 6.1：
/// `Movie.srt` 和 `Movie.<tag>.ass` 都属于 `Movie.mkv`。
enum SubtitleMatcher {
    static let extensions: Set<String> = ["srt", "ass", "ssa", "vtt", "sup"]

    /// 只看扩展名，不分大小写，不检查文件是否存在。
    static func isSubtitle(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }

    struct Match: Equatable {
        let url: URL
        /// 视频名之后的 tag，如 `zh`、`chs`，不含紧跟视频名的视频扩展名；没有 tag 时为 nil。
        /// 按内容去重后，没有语言的那份会沿用被隐藏那份的 tag。
        let tag: String?
        /// 名字里带的是别的视频扩展名，例如 `Movie.mkv.srt` 归了 `Movie.mp4`。那个视频已经不在，字幕是接过来的。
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
            // 紧跟视频名的视频扩展名不算 tag，例如 `Movie.mkv.zh.srt`。同目录有那个扩展名的同名视频时只归它，
            // 没有时说明视频被删或改了封装，归剩下的同名视频。扩展名比较和 `VideoFile` 一样不分大小写。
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

    /// 返回同目录的其他视频。名字更长的如 `Movie.Part2.mkv` 占住 `Movie.Part2.*`，
    /// 同名不同扩展名的如 `Movie.mp4` 占住 `Movie.mp4.*`。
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

    /// 常见的中文发布 tag 不是语言代码，引擎会把 `sc` 当成撒丁语，所以转成 BCP 47，其余 tag 原样返回。
    /// 纯数字是 `importDestination` 生成的导入序号，不是语言。
    static func language(forTag tag: String?) -> String? {
        switch tag?.lowercased() {
        case "chs", "sc", "gb", "zh-cn": "zh-Hans"
        case "cht", "tc", "big5", "zh-tw": "zh-Hant"
        case let number? where number.allSatisfy(\.isNumber): nil
        default: tag
        }
    }

    /// 返回视频从 `oldStem` 改名为 `newStem` 后名下字幕的新文件名，视频名之后的部分原样保留，
    /// 例如 `Movie.zh.srt` 改为 `New.zh.srt`，`Movie.mkv.srt` 改为 `New.mkv.srt`。不以 `oldStem.` 开头时返回 nil。
    static func renamedSubtitle(_ fileName: String, from oldStem: String, to newStem: String) -> String? {
        fileName.hasPrefix(oldStem + ".") ? newStem + fileName.dropFirst(oldStem.count) : nil
    }

    /// 这个视频已有内容完全相同的字幕时直接复用，避免复制后重复列出。
    /// 否则按 PRD 6.2 依次尝试 `Movie.srt`、`Movie.2.srt` 等，不覆盖已有文件，
    /// 并跳过会被归到另一个视频名下的序号，例如已有 `Movie.2.mkv` 时不用 `Movie.2.srt`。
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
        // 有同名不同扩展名的视频时用视频全名，例如 `Movie.mkv.srt`。否则 `Movie.srt` 会被它们共用，
        // 给这个视频导入的字幕会出现在对方的列表里。全名被名字更长的视频占住时退回视频名。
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

    /// 候选只能是文件：名为 `Movie.srt` 的文件夹按扩展名会被当成字幕。
    private static func files(
        in directory: URL, options: FileManager.DirectoryEnumerationOptions
    ) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: options
        )
        .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true }
    }

    /// 内容完全相同的字幕只留一份。同一字幕给两个同名视频各导入一次、之后删掉一个视频时，剩下的那个不该列出两次。
    /// 因为记住的选择认文件名，所以先留自己名下而非接过来的字幕，再留带语言的字幕。
    /// 留下的那份没有语言时沿用被隐藏那份的 tag，语言偏好才选得中它。
    private static func uniqueByContent(_ matches: [Match]) -> [Match] {
        func order(_ match: Match) -> (Int, String) {
            ((match.isAdopted ? 2 : 0) + (language(forTag: match.tag) == nil ? 1 : 0), match.url.lastPathComponent)
        }
        // shortcut: 每次打开视频都在主 actor 上同步比较内容，文本字幕没问题；如果 `.sup` 大字幕引起卡顿，改到 actor 外。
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
