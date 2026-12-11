import Foundation

struct VideoFile: Identifiable, Hashable {
    static let extensions: Set<String> = ["mkv", "mp4", "m4v", "mov", "avi", "ts", "m2ts", "webm", "flv", "wmv"]

    /// 只看扩展名，不分大小写，例如 `MOVIE.MKV` 也算，不检查文件是否存在。
    static func isVideo(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }

    let url: URL
    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
}
