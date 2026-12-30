import Foundation
import OSLog
import SwiftData

@MainActor final class PlaybackStore {
    private let container: ModelContainer
    private let documents: URL
    private let log = Logger(subsystem: "app.moov.Moov", category: "PlaybackStore")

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

    func continueWatchingSnapshot(
        excluding hidden: Set<URL> = []
    ) -> (file: VideoFile, snapshot: PlaybackSnapshot)? {
        let hiddenPaths = hidden.map { Self.relativePath(for: $0, documents: documents) }
        for record in allRecords()
        where ResumePolicy.startPosition(saved: record.position, duration: record.duration) > 0
            && !hiddenPaths.contains(where: { Self.isAtOrUnder($0, record.relativePath) })
        {
            let url = Self.url(forRelativePath: record.relativePath, documents: documents)
            guard let size = Self.fileSize(at: url),
                Self.isSameFile(recordedSize: record.fileSize, currentSize: size)
            else { continue }
            return (VideoFile(url: url), Self.snapshot(of: record))
        }
        return nil
    }

    /// 加载失败也会留下播放记录，用时长排除这些记录。
    /// 主线程逐条校验文件大小。若片库刷新变慢，改用枚举目录时读到的大小。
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

    /// 移动不会覆盖文件。即使源文件没有播放记录，也要清除目标路径残留的进度。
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

        // 先保存删除结果，再更新路径，否则会违反 `relativePath` 的唯一约束。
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
            // 保存失败时保留未提交的改动，等下次保存一起重试。
            log.error("save failed: \(error, privacy: .public)")
        }
    }

    /// 只解析父目录的符号链接，让 `/var` 和 `/private/var` 共用同一个键，文件移走后键也不变。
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

    /// 直接读盘，绕过 URL 缓存的文件大小。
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
            log.error("fetch records failed: \(error, privacy: .public)")
            return []
        }
    }
}
