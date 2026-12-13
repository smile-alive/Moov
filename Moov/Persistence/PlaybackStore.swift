import Foundation
import OSLog
import SwiftData

@MainActor final class PlaybackStore {
    private let container: ModelContainer
    private let documents: URL
    private let log = Logger(subsystem: "dev.moov.app", category: "PlaybackStore")

    init(container: ModelContainer, documents: URL = .documentsDirectory) {
        self.container = container
        self.documents = documents
    }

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

    func allRecords() -> [PlaybackRecord] {
        fetch(FetchDescriptor(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))
    }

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

    func moved(from: URL, to: URL, renamedSubtitleKey: (String) -> String) {
        moved([FileMove(from: from, to: to)]) { key, _ in renamedSubtitleKey(key) }
    }

    /// 一批移动只读一次全表。移动和改名从不覆盖已有文件，所以目标路径下的记录都是外部删掉的文件留下的，
    /// 先删掉，否则从没播过的视频移过去会接上别人的进度。
    func moved(_ moves: [FileMove], renamedSubtitleKey: (String, FileMove) -> String) {
        let paths = moves.map {
            (
                move: $0, old: Self.relativePath(for: $0.from, documents: documents),
                new: Self.relativePath(for: $0.to, documents: documents)
            )
        }
        .filter { $0.old != $0.new }
        guard !paths.isEmpty else { return }
        let records = allRecords()
        let renames = records.compactMap { record in
            paths.lazy.compactMap { entry in
                Self.replacingPrefix(entry.old, with: entry.new, in: record.relativePath)
                    .map { (record: record, path: $0, entry: entry) }
            }.first
        }

        // relativePath 是 unique，先把目标路径上的旧记录删掉并保存，再改 key，免得同一次保存里撞上约束。
        let moving = Set(renames.map(\.record.relativePath))
        for record in records
        where !moving.contains(record.relativePath)
            && paths.contains(where: { Self.isAtOrUnder($0.new, record.relativePath) })
        {
            container.mainContext.delete(record)
        }
        save()

        for (record, path, entry) in renames {
            if record.relativePath == entry.old, let key = record.subtitleKey {
                let renamed = renamedSubtitleKey(key, entry.move)
                if renamed != key { record.subtitleKey = renamed }
            }
            record.relativePath = path
        }
        save()
    }

    /// 一批删除只读一次全表。
    func removed(_ urls: [URL]) {
        let paths = urls.map { Self.relativePath(for: $0, documents: documents) }
        guard !paths.isEmpty else { return }
        for record in allRecords() where paths.contains(where: { Self.isAtOrUnder($0, record.relativePath) }) {
            container.mainContext.delete(record)
        }
        save()
    }

    private static func isAtOrUnder(_ path: String, _ candidate: String) -> Bool {
        candidate == path || candidate.hasPrefix(path + "/")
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

    nonisolated static func url(forRelativePath path: String, documents: URL = .documentsDirectory) -> URL {
        path.hasPrefix("/") ? URL(filePath: path) : documents.appending(path: path)
    }

    nonisolated static func isSameFile(recordedSize: Int64?, currentSize: Int64?) -> Bool {
        guard let recordedSize, let currentSize else { return true }
        return recordedSize == currentSize
    }

    /// 直接读磁盘，不用 URL 上可能缓存着的 resource value。
    nonisolated static func fileSize(at url: URL) -> Int64? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
        return (attributes?[.size] as? NSNumber)?.int64Value
    }

    private static func snapshot(of record: PlaybackRecord) -> PlaybackSnapshot {
        PlaybackSnapshot(position: record.position, duration: record.duration, updatedAt: record.updatedAt)
    }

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
