import Foundation
import Testing
import UniformTypeIdentifiers

@testable import Moov

struct LibraryManageTests {
    private let english = Locale(identifier: "en")
    private let chinese = Locale(identifier: "zh-Hans")
    private let documents = URL(filePath: "/Documents", directoryHint: .isDirectory)

    private func url(_ path: String) -> URL { documents.appending(path: path) }

    // MARK: 移动目标

    @Test func moveDestinationMarksCurrentAndMovedSubtree() {
        let items = [url("Films"), url("Movie.mkv")]
        let source = MoveDestination.source(of: items)
        #expect(MoveDestination.status(of: documents, moving: items, from: source) == .current)
        #expect(MoveDestination.status(of: url("Films"), moving: items, from: source) == .insideMovedFolder)
        #expect(MoveDestination.status(of: url("Films/2024"), moving: items, from: source) == .insideMovedFolder)
        // 只是名字以它开头的兄弟文件夹不算子孙。
        #expect(MoveDestination.status(of: url("Films 2"), moving: items, from: source) == .available)
        #expect(MoveDestination.status(of: url("Shows/Films"), moving: items, from: source) == .available)
    }

    @Test func moveSourceIsNilWhenItemsComeFromDifferentFolders() {
        #expect(MoveDestination.source(of: [url("A/x.mkv"), url("B/y.mkv")]) == nil)
        let source = MoveDestination.source(of: [url("A/x.mkv"), url("A/y.mkv")])
        #expect(source.map { MoveDestination.status(of: url("A"), moving: [], from: $0) } == .current)
    }

    // MARK: 导入

    /// 进度卡片的「取消」取消的是调用方的 Task，要靠 ImportRunner 转给在主线程之外跑的拷贝。
    @MainActor @Test func cancellingTheCallerCancelsTheImportWork() async {
        let task = Task { @MainActor in
            try await ImportRunner.run(onProgress: { _ in }) { _ in
                // 等待有上限，取消没传过来时拷贝照常结束，测试失败而不是一直等。
                for _ in 0..<5_000 {
                    if Task.isCancelled { break }
                    usleep(1_000)
                }
                try Task.checkCancellation()
            }
        }
        task.cancel()

        await #expect(throws: CancellationError.self) { try await task.value }
    }

    // MARK: 删除确认

    @Test func deletionTextForVideos() {
        let one = DeletionRequest(items: [url("a.mkv")], videos: 1, subtitles: 0, folders: 0)
        #expect(one.title(locale: english) == "Delete 1 video?")
        #expect(one.message(locale: english) == "This can't be undone.")
        let withSubtitles = DeletionRequest(items: [url("a.mkv"), url("b.mkv")], videos: 2, subtitles: 3, folders: 0)
        #expect(withSubtitles.title(locale: english) == "Delete 2 videos and 3 matching subtitles?")
        #expect(withSubtitles.title(locale: chinese) == "删除 2 个视频及 3 个同名字幕？")
        #expect(withSubtitles.message(locale: chinese) == "删除后无法恢复。")
        let oneSubtitle = DeletionRequest(items: [url("a.mkv")], videos: 1, subtitles: 1, folders: 0)
        #expect(oneSubtitle.title(locale: english) == "Delete 1 video and 1 matching subtitle?")
    }

    @Test func deletionTextForFolders() {
        let folder = DeletionRequest(items: [url("Films")], videos: 4, subtitles: 0, folders: 1)
        #expect(folder.title(locale: english) == "Delete 1 item?")
        #expect(folder.message(locale: english) == "Includes 4 videos. This can't be undone.")
        #expect(folder.message(locale: chinese) == "其中包含 4 个视频。删除后无法恢复。")
        let mixed = DeletionRequest(items: [url("Films"), url("a.mkv")], videos: 5, subtitles: 1, folders: 1)
        #expect(mixed.title(locale: chinese) == "删除 2 项？")
        #expect(mixed.message(locale: english) == "Includes 5 videos and 1 matching subtitle. This can't be undone.")
        let empty = DeletionRequest(items: [url("Empty")], videos: 0, subtitles: 0, folders: 1)
        #expect(empty.message(locale: chinese) == "删除后无法恢复。")
    }

    // MARK: 用 Moov 打开

    @Test func incomingFileLocation() {
        #expect(IncomingFile.location(of: url("Inbox/Movie.mkv"), documents: documents) == .inbox)
        #expect(IncomingFile.location(of: url("Movie.mkv"), documents: documents) == .library)
        #expect(IncomingFile.location(of: url("Films/Movie.mkv"), documents: documents) == .library)
        #expect(IncomingFile.location(of: url("Inboxes/Movie.mkv"), documents: documents) == .library)
        #expect(IncomingFile.location(of: URL(filePath: "/Other/Movie.mkv"), documents: documents) == .external)
    }

    @Test func incomingFilePlacesIntoLibraryRoot() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "IncomingFileTests-\(UUID().uuidString)")
        let library = root.appending(path: "Documents")
        let outside = root.appending(path: "Outside")
        defer { try? FileManager.default.removeItem(at: root) }
        for folder in [library.appending(path: "Inbox"), outside] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data().write(to: library.appending(path: "Inbox/A.mkv"))
        try Data().write(to: outside.appending(path: "B.mp4"))
        try Data().write(to: library.appending(path: "C.mkv"))

        let fromInbox = try IncomingFile.place(library.appending(path: "Inbox/A.mkv"), documents: library)
        #expect(fromInbox.lastPathComponent == "A.mkv")
        #expect(FileManager.default.fileExists(atPath: library.appending(path: "A.mkv").path(percentEncoded: false)))
        #expect(
            !FileManager.default.fileExists(atPath: library.appending(path: "Inbox/A.mkv").path(percentEncoded: false)))

        let external = try IncomingFile.place(outside.appending(path: "B.mp4"), documents: library)
        #expect(external.lastPathComponent == "B.mp4")
        #expect(FileManager.default.fileExists(atPath: library.appending(path: "B.mp4").path(percentEncoded: false)))
        #expect(FileManager.default.fileExists(atPath: outside.appending(path: "B.mp4").path(percentEncoded: false)))

        let inPlace = library.appending(path: "C.mkv")
        #expect(try IncomingFile.place(inPlace, documents: library) == inPlace)
    }

    /// 重复「用 Moov 打开」同一个文件时，根目录已有同名同大小的就直接用它，不再多复制一份；大小不同才加序号。
    @Test func incomingFileReusesTheSameFileAlreadyInTheRoot() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "IncomingFileTests-\(UUID().uuidString)")
        let library = root.appending(path: "Documents")
        let outside = root.appending(path: "Outside")
        defer { try? FileManager.default.removeItem(at: root) }
        for folder in [library.appending(path: "Inbox"), outside] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        func names() throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: library.path(percentEncoded: false)).sorted()
        }
        try Data(count: 7).write(to: library.appending(path: "A.mkv"))
        try Data(count: 9).write(to: library.appending(path: "B.mp4"))

        try Data(count: 7).write(to: library.appending(path: "Inbox/A.mkv"))
        #expect(
            try IncomingFile.place(library.appending(path: "Inbox/A.mkv"), documents: library)
                == library.appending(path: "A.mkv"))
        #expect(
            try FileManager.default.contentsOfDirectory(
                atPath: library.appending(path: "Inbox").path(percentEncoded: false)
            ).isEmpty)

        try Data(count: 9).write(to: outside.appending(path: "B.mp4"))
        #expect(
            try IncomingFile.place(outside.appending(path: "B.mp4"), documents: library)
                == library.appending(path: "B.mp4"))
        #expect(try names() == ["A.mkv", "B.mp4", "Inbox"])

        try Data(count: 8).write(to: library.appending(path: "Inbox/A.mkv"))
        #expect(
            try IncomingFile.place(library.appending(path: "Inbox/A.mkv"), documents: library).lastPathComponent
                == "A 2.mkv")
        try Data(count: 8).write(to: outside.appending(path: "B.mp4"))
        #expect(
            try IncomingFile.place(outside.appending(path: "B.mp4"), documents: library).lastPathComponent == "B 2.mp4")
    }

    // MARK: 导入类型

    /// 依赖 Info.plist 的 `UTImportedTypeDeclarations`。测试以 App 为宿主运行，读的是 App 的声明。
    @Test func everyVideoExtensionHasDeclaredMovieType() {
        for ext in VideoFile.extensions {
            let type = UTType(filenameExtension: ext)
            #expect(type?.isDeclared == true, "\(ext)")
            #expect(type?.conforms(to: .movie) == true, "\(ext)")
        }
        #expect(ImportTypes.all.count == VideoFile.extensions.count + SubtitleMatcher.extensions.count)
    }

    /// 「用 Moov 打开」声明的类型要正好覆盖 `VideoFile.extensions`，多了的话被拒的文件会留在 Inbox。
    @Test func openInDocumentTypesMatchSupportedExtensions() throws {
        let documentTypes = try #require(Bundle.main.infoDictionary?["CFBundleDocumentTypes"] as? [[String: Any]])
        let declared = documentTypes.flatMap { $0["LSItemContentTypes"] as? [String] ?? [] }.compactMap { UTType($0) }
        for ext in VideoFile.extensions {
            let type = try #require(UTType(filenameExtension: ext), "\(ext)")
            #expect(declared.contains { type.conforms(to: $0) }, "\(ext) maps to \(type.identifier)")
        }
        for ext in ["mpg", "mpeg", "3gp", "m2v"] {
            let type = try #require(UTType(filenameExtension: ext), "\(ext)")
            #expect(!declared.contains { type.conforms(to: $0) }, "\(ext) maps to \(type.identifier)")
        }
    }

    // MARK: 预览详情

    @Test func menuDetailShowsWhatIsKnown() {
        let info = MediaInfo(
            duration: 9832, containerFormat: "matroska,webm", width: 3840, height: 2160, isHDR: true,
            videoCodec: "hevc",
            hdrFormat: "HDR10")
        #expect(
            MediaInfo.detail(info, size: 58_200_000_000, subtitleCount: 2, locale: english)
                == "2:43:52 · 4K HEVC HDR10 · 58.2 GB · 2 subtitles")
        #expect(
            MediaInfo.detail(info, size: 0, subtitleCount: 1, locale: chinese) == "2:43:52 · 4K HEVC HDR10 · 含 1 个字幕")
        #expect(MediaInfo.detail(nil, size: 0, subtitleCount: 0, locale: english).isEmpty)
    }
}
