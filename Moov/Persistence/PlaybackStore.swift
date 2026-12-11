import Foundation
import OSLog
import SwiftData

/// 在主 actor 上访问播放记录。由 `MoovApp` 创建一次，再显式向下传递。
@MainActor final class PlaybackStore {
    private let container: ModelContainer
    /// 记录 key 的相对起点，测试传临时目录。
    private let documents: URL
    private let log = Logger(subsystem: "dev.moov.app", category: "PlaybackStore")

    init(container: ModelContainer, documents: URL = .documentsDirectory) {
        self.container = container
        self.documents = documents
    }

    /// 返回或插入视频的播放记录，供播放页使用。片库列表只读值快照，应调用 `snapshots()`。
    /// 同一路径上的文件大小变化时，说明已换成另一个文件，清空旧进度和字幕选择并按新文件对待。
    func record(for file: VideoFile) -> PlaybackRecord {
        let size = Self.fileSize(at: file.url)
        if let existing = existingRecord(for: file) {
            if !Self.isSameFile(recordedSize: existing.fileSize, currentSize: size) {
                existing.position = 0
                existing.duration = 0
                existing.subtitleKey = nil
                existing.subtitleOffset = 0
            }
            if let size, existing.fileSize != size { existing.fileSize = size }
            return existing
        }
        let record = PlaybackRecord(relativePath: Self.relativePath(for: file.url, documents: documents))
        record.fileSize = size
        container.mainContext.insert(record)
        return record
    }

    func existingRecord(for file: VideoFile) -> PlaybackRecord? {
        let path = Self.relativePath(for: file.url, documents: documents)
        var descriptor = FetchDescriptor<PlaybackRecord>(predicate: #Predicate { $0.relativePath == path })
        descriptor.fetchLimit = 1
        return fetch(descriptor).first
    }

    /// 全部记录，最近更新的在前。
    func allRecords() -> [PlaybackRecord] {
        fetch(FetchDescriptor(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))
    }

    /// 返回「继续观看」的视频和进度，规则见 PRD 4.2，即最近更新、打开会从断点续播且文件仍在的记录。
    /// 和播放器共用 `ResumePolicy`，点进去会从头播放的记录不列出，包括看得太少、快看完或时长未知的情况。
    /// 同一路径已换成另一个文件的记录跳过。
    func continueWatchingSnapshot() -> (file: VideoFile, snapshot: PlaybackSnapshot)? {
        for record in allRecords()
        where ResumePolicy.startPosition(saved: record.position, duration: record.duration) > 0 {
            let url = Self.url(forRelativePath: record.relativePath, documents: documents)
            // 文件不在时读不到大小，同时充当存在检查。
            guard let size = Self.fileSize(at: url),
                Self.isSameFile(recordedSize: record.fileSize, currentSize: size)
            else { continue }
            return (VideoFile(url: url), Self.snapshot(of: record))
        }
        return nil
    }

    /// 成功加载过的记录的值快照，key 是 `relativePath`。同一路径已换成另一个文件的记录不给出。
    /// 播放器打开时就插入记录，duration 要等加载成功后保存进度才写入，所以打不开或加载中就退出的视频不会算作「最近播放」。
    /// shortcut: 每条存了大小的记录在主线程 stat 一次，几百条以内无感；记录上千条卡顿时改成由调用方传入已知的文件大小。
    func snapshots() -> [String: PlaybackSnapshot] {
        var result: [String: PlaybackSnapshot] = [:]
        for record in allRecords() where record.duration > 0 {
            if record.fileSize != nil {
                let url = Self.url(forRelativePath: record.relativePath, documents: documents)
                guard Self.isSameFile(recordedSize: record.fileSize, currentSize: Self.fileSize(at: url)) else {
                    continue
                }
            }
            result[record.relativePath] = Self.snapshot(of: record)
        }
        return result
    }

    /// 视频或文件夹在 App 内被移动或改名后调用，`from` 是移动前的位置。文件夹下的记录按路径前缀一起改。
    /// 路径正好是 `from` 的那条记录，字幕 key 换成 `renamedSubtitleKey` 算出的值。
    /// 视频改名时外挂字幕跟着改名，改名规则由调用方给出，存储层不知道字幕怎么命名。
    func moved(from: URL, to: URL, renamedSubtitleKey: (String) -> String) {
        let old = Self.relativePath(for: from, documents: documents)
        let new = Self.relativePath(for: to, documents: documents)
        guard old != new else { return }
        let records = allRecords()
        let renames = records.compactMap { record in
            Self.replacingPrefix(old, with: new, in: record.relativePath).map { (record: record, path: $0) }
        }
        guard !renames.isEmpty else { return }

        // relativePath 是 unique，先把目标路径上的旧记录删掉并保存，再改 key，免得同一次保存里撞上约束。
        let targets = Set(renames.map(\.path))
        let moving = Set(renames.map(\.record.relativePath))
        for record in records where targets.contains(record.relativePath) && !moving.contains(record.relativePath) {
            container.mainContext.delete(record)
        }
        save()

        for (record, path) in renames {
            if record.relativePath == old, let key = record.subtitleKey {
                let renamed = renamedSubtitleKey(key)
                if renamed != key { record.subtitleKey = renamed }
            }
            record.relativePath = path
        }
        save()
    }

    /// 视频或文件夹在 App 内被删除后调用。文件夹下的记录按路径前缀一起删。
    func removed(_ url: URL) {
        let path = Self.relativePath(for: url, documents: documents)
        for record in allRecords() where record.relativePath == path || record.relativePath.hasPrefix(path + "/") {
            container.mainContext.delete(record)
        }
        save()
    }

    func save() {
        guard container.mainContext.hasChanges else { return }
        do {
            try container.mainContext.save()
        } catch {
            // 磁盘满等 I/O 失败是环境问题，不能让播放中断，改动留在 context 里等下一次 save 重试。
            log.error("save failed: \(error, privacy: .public)")
        }
    }

    /// 计算记录的 key。文件在 `documents` 之下时返回相对路径，否则返回完整路径。
    /// 只解析父目录的 symlink，这样 `/private/var` 和 `/var` 得到同一个 key。
    /// 不存在的路径解析结果可能不同，只解析父目录也能保证文件移走或删掉后旧 URL 算出的 key 不变。
    nonisolated static func relativePath(for url: URL, documents: URL = .documentsDirectory) -> String {
        let file = url.standardizedFileURL
        let path = file.deletingLastPathComponent().resolvingSymlinksInPath()
            .appending(path: file.lastPathComponent).path(percentEncoded: false)
        var root = documents.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
        if !root.hasSuffix("/") { root += "/" }
        return path.hasPrefix(root) ? String(path.dropFirst(root.count)) : path
    }

    /// `relativePath(for:)` 的反向转换。完整路径原样使用，相对路径接在 `documents` 后。
    nonisolated static func url(forRelativePath path: String, documents: URL = .documentsDirectory) -> URL {
        path.hasPrefix("/") ? URL(filePath: path) : documents.appending(path: path)
    }

    /// 判断记录和磁盘上的文件是不是同一个。加字段前的旧记录没存大小，或者现在读不到大小时，照常沿用。
    nonisolated static func isSameFile(recordedSize: Int64?, currentSize: Int64?) -> Bool {
        guard let recordedSize, let currentSize else { return true }
        return recordedSize == currentSize
    }

    /// 直接读磁盘，不用 URL 上可能缓存着的 resource value。文件不在或读不到时返回 nil。
    nonisolated static func fileSize(at url: URL) -> Int64? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
        return (attributes?[.size] as? NSNumber)?.int64Value
    }

    private static func snapshot(of record: PlaybackRecord) -> PlaybackSnapshot {
        PlaybackSnapshot(position: record.position, duration: record.duration, updatedAt: record.updatedAt)
    }

    /// `path` 等于 `prefix` 或在它下面时，把开头换成 `replacement`；否则返回 nil。
    private nonisolated static func replacingPrefix(
        _ prefix: String, with replacement: String, in path: String
    ) -> String? {
        if path == prefix { return replacement }
        return path.hasPrefix(prefix + "/") ? replacement + path.dropFirst(prefix.count) : nil
    }

    private func fetch(_ descriptor: FetchDescriptor<PlaybackRecord>) -> [PlaybackRecord] {
        do {
            return try container.mainContext.fetch(descriptor)
        } catch {
            // 读不出来是磁盘或存储的问题，按没有记录处理；Debug 安装包也不该因此在播放中崩溃。
            log.error("fetch records failed: \(error, privacy: .public)")
            return []
        }
    }
}
