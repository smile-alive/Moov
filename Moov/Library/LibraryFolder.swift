import Foundation

/// 片库列表里的一个子文件夹。
struct LibraryFolder: Identifiable, Hashable {
    let url: URL
    /// 含子文件夹里的视频。
    let videoCount: Int

    var id: URL { url }
    var name: String { url.lastPathComponent }
}
