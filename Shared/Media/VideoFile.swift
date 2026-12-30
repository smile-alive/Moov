import Foundation

nonisolated struct VideoFile: Identifiable, Hashable {
    static let extensions: Set<String> = ["mkv", "mp4", "m4v", "mov", "avi", "ts", "m2ts", "webm", "flv", "wmv"]

    static func isVideo(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }

    let url: URL
    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
}
