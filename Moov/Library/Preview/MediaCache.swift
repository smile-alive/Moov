import CryptoKit
import Foundation
import OSLog
import UIKit

/// 只有 JSON 没有 JPEG 时，按取帧失败处理，同一缓存键不再重试。
/// 旧条目由系统清理。若缓存过大，再按片库中的文件筛除过期条目。
enum MediaCache {
    static let directory = URL.cachesDirectory.appending(path: "LibraryPreviews", directoryHint: .isDirectory)

    private static let log = Logger(subsystem: "app.moov.Moov", category: "MediaCache")

    /// `MediaInfo` 格式变化时递增版本号。若批量移动后重复取帧影响性能，改用卷和文件编号代替路径。
    static func key(relativePath: String, size: Int, modified: Date) -> String {
        let source = "2\n\(relativePath)\n\(size)\n\(modified.timeIntervalSince1970)"
        return SHA256.hash(data: Data(source.utf8)).map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
    }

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
