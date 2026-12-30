import Foundation
import OSLog
import UIKit

/// 只有 JSON 没有 JPEG 时，按取帧失败处理，同一缓存键不再重试。
/// 旧条目由系统清理。若缓存过大，再按片库中的文件筛除过期条目。
nonisolated enum MediaCache {
    static let directory = URL.cachesDirectory.appending(path: "LibraryPreviews", directoryHint: .isDirectory)

    private static let log = Logger(subsystem: "app.moov.Moov", category: "MediaCache")

    static func read(_ key: String, in directory: URL = directory) -> MediaPreview? {
        guard let data = try? Data(contentsOf: directory.appending(path: key + ".json")),
            let info = try? JSONDecoder().decode(MediaInfo.self, from: data)
        else { return nil }
        let thumbnail = (try? Data(contentsOf: directory.appending(path: key + ".jpg")))
            .flatMap(UIImage.init(data:))
            .map { $0.preparingForDisplay() ?? $0 }
        return MediaPreview(info: info, thumbnail: thumbnail)
    }

    /// JSON 标记缓存写入完成，必须最后写。
    static func write(_ info: MediaInfo, jpeg: Data?, key: String, in directory: URL = directory) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if let jpeg { try jpeg.write(to: directory.appending(path: key + ".jpg"), options: .atomic) }
            try JSONEncoder().encode(info).write(to: directory.appending(path: key + ".json"), options: .atomic)
        } catch {
            log.error("write failed: \(error, privacy: .public)")
        }
    }
}
