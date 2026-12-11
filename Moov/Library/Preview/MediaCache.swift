import CryptoKit
import Foundation
import OSLog
import UIKit

/// 缩略图和媒体信息的磁盘缓存，放在 Caches：`<key>.json` 存 `MediaInfo`，`<key>.jpg` 存缩略图。
/// 有 json 没有 jpg 表示取帧失败过，同一个 key 不再重试。
/// shortcut: 删除或改动后的旧条目不清理，靠系统在空间紧张时清 Caches；缓存明显膨胀时按片库现有 key 清理。
enum MediaCache {
    static let directory = URL.cachesDirectory.appending(path: "LibraryPreviews", directoryHint: .isDirectory)

    private static let log = Logger(subsystem: "dev.moov.app", category: "MediaCache")

    /// 路径、大小、修改时间任一变化都换 key，文件被替换或改名后会重新生成。
    /// `MediaInfo` 增加字段时递增版本，旧条目换 key 后自然作废、重新生成一次。
    /// shortcut: 改名、移动（含文件夹改名、移动）内容没变也会重新探测、取帧，旧条目成为孤立文件；
    /// 用户整理大文件夹后明显卡顿时改用 inode（volume + `systemFileNumber`）加大小、修改时间做 key。
    static func key(relativePath: String, size: Int, modified: Date) -> String {
        let source = "2\n\(relativePath)\n\(size)\n\(modified.timeIntervalSince1970)"
        return SHA256.hash(data: Data(source.utf8)).map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
    }

    /// 同步读盘并解码图片，不要在主线程调用。
    static func read(_ key: String, in directory: URL = directory) -> MediaPreview? {
        guard let data = try? Data(contentsOf: directory.appending(path: key + ".json")),
            let info = try? JSONDecoder().decode(MediaInfo.self, from: data)
        else { return nil }
        let thumbnail = (try? Data(contentsOf: directory.appending(path: key + ".jpg")))
            .flatMap(UIImage.init(data:))
            .map { $0.preparingForDisplay() ?? $0 }
        return MediaPreview(info: info, thumbnail: thumbnail)
    }

    /// 先写图片再写 json。json 是「已生成」的标记，中途失败时下次会重新生成。
    static func write(_ info: MediaInfo, jpeg: Data?, key: String, in directory: URL = directory) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if let jpeg { try jpeg.write(to: directory.appending(path: key + ".jpg"), options: .atomic) }
            try JSONEncoder().encode(info).write(to: directory.appending(path: key + ".json"), options: .atomic)
        } catch {
            // 写不进缓存只会让下次重新生成，不影响这次显示。
            log.error("write failed: \(error, privacy: .public)")
        }
    }
}
