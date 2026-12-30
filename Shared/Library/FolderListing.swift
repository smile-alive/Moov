import Foundation

nonisolated struct FolderListing {
    var folders: [LibraryFolder]
    var videos: [LibraryVideo]

    var isEmpty: Bool { folders.isEmpty && videos.isEmpty }

    /// 递归计数会阻塞调用线程。跳过枚举后消失的条目，以便显示其余文件。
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

    static func allVideos(under directory: URL, documents: URL = .documentsDirectory) throws -> [LibraryVideo] {
        try LibraryFiles.allVideos(under: directory, documents: documents).compactMap {
            try? LibraryVideo(file: $0, documents: documents)
        }
    }
}
