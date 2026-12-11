import Foundation

/// 一个目录的片库内容。文件夹按名称排，视频的顺序由 `LibrarySort` 决定。
struct FolderListing {
    var folders: [LibraryFolder]
    var videos: [LibraryVideo]

    var isEmpty: Bool { folders.isEmpty && videos.isEmpty }

    /// 列目录、递归计数并读取文件属性，同步阻塞，不要在主线程调用。只有目录本身读不了才抛错；
    /// 列出之后才消失的单项（拷贝、删除正进行到一半）直接跳过，不让整页变成读取失败。
    static func load(_ directory: URL, documents: URL = .documentsDirectory) throws -> FolderListing {
        let (folders, videos) = try LibraryFiles.contents(of: directory, documents: documents)
        return FolderListing(
            folders: folders.compactMap { url in
                (try? LibraryFiles.videoCount(in: url, documents: documents)).map {
                    LibraryFolder(url: url, videoCount: $0)
                }
            },
            videos: videos.compactMap { try? LibraryVideo(file: $0, documents: documents) })
    }

    /// 目录及其子目录里的全部视频（搜索用），同步阻塞，不要在主线程调用。单项的处理同 `load`。
    static func allVideos(under directory: URL, documents: URL = .documentsDirectory) throws -> [LibraryVideo] {
        try LibraryFiles.allVideos(under: directory, documents: documents).compactMap {
            try? LibraryVideo(file: $0, documents: documents)
        }
    }
}
