import Foundation
import Testing

@testable import Moov

/// 每个测试在自己的临时目录里操作真实文件，`root` 同时充当 Documents。
final class LibraryFilesTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: "LibraryFilesTests-\(UUID().uuidString)")

    init() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func url(_ path: String) -> URL {
        root.appending(path: path)
    }

    private func touch(_ paths: String..., contents: String = "") throws {
        for path in paths {
            let file = url(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(contents.utf8).write(to: file)
        }
    }

    private func mkdir(_ path: String) throws {
        try FileManager.default.createDirectory(at: url(path), withIntermediateDirectories: true)
    }

    private func names(_ path: String = "") throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url(path).path(percentEncoded: false)).sorted()
    }

    // MARK: 浏览

    @Test func listsFoldersAndVideosSkippingHiddenFilesAndRootInbox() throws {
        try touch(
            "b.mkv", "a 10.mp4", "a 2.mp4", ".hidden.mkv", "notes.txt", "a 2.srt", "Inbox/x.mkv", "Films/Inbox/y.mkv")
        try mkdir("Anime")
        try mkdir(".git")

        let top = try LibraryFiles.contents(of: root, documents: root)
        #expect(top.folders.map(\.lastPathComponent) == ["Anime", "Films"])
        #expect(top.videos.map(\.url.lastPathComponent) == ["a 2.mp4", "a 10.mp4", "b.mkv"])
        #expect(
            try LibraryFiles.contents(of: url("Films"), documents: root).folders.map(\.lastPathComponent) == ["Inbox"])
    }

    @Test func countsVideosRecursively() throws {
        try touch("Films/a.mkv", "Films/Sub/b.mp4", "Films/Sub/b.srt", "Films/Sub/Deep/c.mov", "d.mkv", "Inbox/x.mkv")

        #expect(try LibraryFiles.videoCount(in: url("Films"), documents: root) == 3)
        #expect(
            try LibraryFiles.allVideos(under: root, documents: root).map(\.url.lastPathComponent).sorted()
                == ["a.mkv", "b.mp4", "c.mov", "d.mkv"])
        let tree = try LibraryFiles.folderTree(under: root, documents: root)
        #expect(tree.map(\.url.lastPathComponent) == [root.lastPathComponent, "Films", "Sub", "Deep"])
        #expect(tree.map(\.depth) == [0, 1, 2, 3])
    }

    // MARK: 命名

    @Test func validatesNames() throws {
        #expect(try LibraryFiles.validatedName("  New Name \n") == "New Name")
        for name in ["", "   ", "a/b", ".hidden", "  .hidden"] {
            #expect(throws: LibraryError.invalidName) { try LibraryFiles.validatedName(name) }
        }
    }

    @Test func uniqueNamesAppendANumber() throws {
        try mkdir("Folder")
        try touch("Movie.mkv", "Movie 2.mkv")

        #expect(LibraryFiles.uniqueName("Folder", in: root) == "Folder 2")
        #expect(LibraryFiles.uniqueName("Movie", pathExtension: "mkv", in: root) == "Movie 3.mkv")
        #expect(LibraryFiles.uniqueName("Other", pathExtension: "mkv", in: root) == "Other.mkv")

        let first = try LibraryFiles.createFolder(named: " 未命名文件夹 ", in: root)
        let second = try LibraryFiles.createFolder(named: "未命名文件夹", in: root)
        #expect(first.lastPathComponent == "未命名文件夹")
        #expect(second.lastPathComponent == "未命名文件夹 2")
        #expect(throws: LibraryError.invalidName) { try LibraryFiles.createFolder(named: "a/b", in: root) }
    }

    /// 根目录的 Inbox 会被片库隐藏，用户不能在根目录造出这个名字；子文件夹里照常可用。
    @Test func rootInboxNameIsReserved() throws {
        try touch("Films/A.mkv", "Shows/Inbox/B.mkv")

        #expect(try LibraryFiles.createFolder(named: "Inbox", in: root, documents: root).lastPathComponent == "Inbox 2")
        #expect(
            try LibraryFiles.createFolder(named: "Inbox", in: url("Films"), documents: root).lastPathComponent
                == "Inbox")
        #expect(throws: LibraryError.nameTaken(url("Inbox"))) {
            try LibraryFiles.rename(self.url("Films"), to: "Inbox", documents: self.root)
        }
        #expect(throws: LibraryError.conflict([url("Shows/Inbox")])) {
            try LibraryFiles.move([self.url("Shows/Inbox")], to: self.root, onConflict: .fail, documents: self.root)
        }
        let moves = try LibraryFiles.move([url("Shows/Inbox")], to: root, onConflict: .keepBoth, documents: root)

        #expect(moves.map(\.to) == [url("Inbox 3")])
        #expect(
            try LibraryFiles.contents(of: root, documents: root).folders.map(\.lastPathComponent)
                == ["Films", "Inbox 2", "Inbox 3", "Shows"])
    }

    // MARK: 重命名

    @Test func renamingAVideoRenamesItsSubtitlesKeepingTheirSuffix() throws {
        try touch(
            "Movie.mkv", "Movie.srt", "Movie.zh.srt", "Movie.mkv.srt", "Other.srt", "Movie.Part2.mkv", "Movie.Part2.srt"
        )

        let move = try LibraryFiles.rename(url("Movie.mkv"), to: " New ")

        #expect(move == FileMove(from: url("Movie.mkv"), to: url("New.mkv")))
        #expect(
            try names() == [
                "Movie.Part2.mkv", "Movie.Part2.srt", "New.mkv", "New.mkv.srt", "New.srt", "New.zh.srt", "Other.srt",
            ])
    }

    @Test func subtitleSharedWithAnotherVideoStaysInPlace() throws {
        try touch("Movie.mkv", "Movie.mp4", "Movie.srt", "Movie.mkv.zh.srt")

        #expect(try LibraryFiles.subtitles(for: url("Movie.mkv")).map(\.lastPathComponent) == ["Movie.mkv.zh.srt"])
        #expect(
            try LibraryFiles.subtitles(for: url("Movie.mkv"), scope: [url("Movie.mp4")]).map(\.lastPathComponent)
                == ["Movie.mkv.zh.srt", "Movie.srt"])

        _ = try LibraryFiles.rename(url("Movie.mkv"), to: "New")
        #expect(try names() == ["Movie.mp4", "Movie.srt", "New.mkv", "New.mkv.zh.srt"])
    }

    @Test func renamingOntoATakenNameThrowsAndLeavesFilesAlone() throws {
        try touch("Movie.mkv", "Movie.zh.srt", "New.zh.srt", "Taken.mkv")
        try mkdir("Films")
        try mkdir("Series")
        let before = try names()

        #expect(throws: LibraryError.nameTaken(url("New.zh.srt"))) {
            try LibraryFiles.rename(self.url("Movie.mkv"), to: "New")
        }
        #expect(throws: LibraryError.nameTaken(url("Taken.mkv"))) {
            try LibraryFiles.rename(self.url("Movie.mkv"), to: "Taken")
        }
        #expect(throws: LibraryError.nameTaken(url("Series"))) {
            try LibraryFiles.rename(self.url("Films"), to: "Series")
        }
        #expect(throws: LibraryError.invalidName) { try LibraryFiles.rename(self.url("Movie.mkv"), to: ".x") }
        #expect(try names() == before)

        #expect(try LibraryFiles.rename(url("Films"), to: "Movies") == FileMove(from: url("Films"), to: url("Movies")))
        #expect(try names().contains("Movies"))
        #expect(
            try LibraryFiles.rename(url("Movie.mkv"), to: " Movie ")
                == FileMove(from: url("Movie.mkv"), to: url("Movie.mkv")))
    }

    /// 字幕因名字超过 255 字节而改名失败时，已经改名的视频要移回去。
    @Test func failedRenameRollsBackTheVideo() throws {
        try touch("Movie.mkv", "Movie.zh.srt")
        let long = String(repeating: "a", count: 250)

        #expect(throws: (any Error).self) { try LibraryFiles.rename(self.url("Movie.mkv"), to: long) }
        #expect(try names() == ["Movie.mkv", "Movie.zh.srt"])
    }

    // MARK: 移动

    @Test func movingAVideoTakesItsSubtitles() throws {
        try touch("Movie.mkv", "Movie.zh.srt", "Other.mkv")
        try mkdir("Films")

        let moves = try LibraryFiles.move([url("Movie.mkv")], to: url("Films"), onConflict: .fail)

        #expect(moves == [FileMove(from: url("Movie.mkv"), to: url("Films/Movie.mkv"))])
        #expect(try names("Films") == ["Movie.mkv", "Movie.zh.srt"])
        #expect(try names() == ["Films", "Other.mkv"])
        #expect(try LibraryFiles.move([url("Other.mkv")], to: root, onConflict: .fail).isEmpty)
        #expect(try names() == ["Films", "Other.mkv"])
    }

    @Test func movingAFolderIntoItselfOrADescendantThrows() throws {
        try mkdir("A/B")

        #expect(throws: LibraryError.moveIntoItself(url("A"))) {
            try LibraryFiles.move([self.url("A")], to: self.url("A"), onConflict: .fail)
        }
        #expect(throws: LibraryError.moveIntoItself(url("A"))) {
            try LibraryFiles.move([self.url("A")], to: self.url("A/B"), onConflict: .fail)
        }
        #expect(try names("A") == ["B"])

        try mkdir("AB")
        #expect(try LibraryFiles.move([url("A")], to: url("AB"), onConflict: .fail).count == 1)
        #expect(try names("AB/A") == ["B"])
    }

    @Test func conflictsAreReportedAndKeepBothRenamesTheWholeGroup() throws {
        try touch("Movie.mkv", "Movie.zh.srt", "Clip.mp4")
        try touch("Films/Movie.zh.srt", contents: "existing")

        let items = [url("Movie.mkv"), url("Clip.mp4")]
        #expect(throws: LibraryError.conflict([url("Movie.mkv")])) {
            try LibraryFiles.move(items, to: self.url("Films"), onConflict: .fail)
        }
        #expect(try names() == ["Clip.mp4", "Films", "Movie.mkv", "Movie.zh.srt"])

        let moves = try LibraryFiles.move(items, to: url("Films"), onConflict: .keepBoth)

        #expect(
            moves == [
                FileMove(from: url("Movie.mkv"), to: url("Films/Movie 2.mkv")),
                FileMove(from: url("Clip.mp4"), to: url("Films/Clip.mp4")),
            ])
        #expect(try names("Films") == ["Clip.mp4", "Movie 2.mkv", "Movie 2.zh.srt", "Movie.zh.srt"])
        #expect(try String(contentsOf: url("Films/Movie.zh.srt"), encoding: .utf8) == "existing")
        #expect(try names() == ["Films"])

        try touch("Archive/Films/x.mkv")
        #expect(
            try LibraryFiles.move([url("Films")], to: url("Archive"), onConflict: .keepBoth).map(\.to) == [
                url("Archive/Films 2")
            ])
    }

    @Test func failedMoveRollsBackTheWholeBatch() throws {
        try touch("A/Movie.mkv", "A/Movie.srt")
        try mkdir("Films")

        #expect(throws: (any Error).self) {
            try LibraryFiles.move(
                [self.url("A/Movie.mkv"), self.url("A/Missing.mkv")], to: self.url("Films"), onConflict: .keepBoth)
        }
        #expect(try names("A") == ["Movie.mkv", "Movie.srt"])
        #expect(try names("Films").isEmpty)
    }

    /// 同一批里先分出去的名字也算占用。`Movie 2.mkv` 不能和被改成 `Movie 2` 的 `Movie.mkv` 撞上。
    @Test func keepBothSkipsNamesTakenEarlierInTheBatch() throws {
        try touch("Movie.mkv", "Movie.srt", "Movie 2.mkv", "Films/Movie.mkv")
        try mkdir("Series/Films")
        try touch("Films 2/x.mkv")
        try mkdir("Shows/Films")
        let items = [url("Movie.mkv"), url("Movie 2.mkv")]

        #expect(throws: LibraryError.conflict(items)) {
            try LibraryFiles.move(items, to: self.url("Films"), onConflict: .fail)
        }

        let moves = try LibraryFiles.move(items, to: url("Films"), onConflict: .keepBoth)

        #expect(moves.map(\.to) == [url("Films/Movie 2.mkv"), url("Films/Movie 2 2.mkv")])
        #expect(try names("Films") == ["Movie 2 2.mkv", "Movie 2.mkv", "Movie 2.srt", "Movie.mkv"])

        // 文件夹同理，来自不同文件夹的同名项也一样。
        let folders = try LibraryFiles.move(
            [url("Series/Films"), url("Shows/Films"), url("Films 2")], to: url("Films"), onConflict: .keepBoth)
        #expect(folders.map(\.to.lastPathComponent) == ["Films", "Films 2", "Films 2 2"])
    }

    /// 同目录同名不同扩展名的视频共用 `Movie.srt`，整体用同一个序号，字幕仍归它们。
    @Test func keepBothNumbersTwinVideosTogether() throws {
        try touch("Movie.mkv", "Movie.mp4", "Movie.srt", "Films/Movie.mp4")

        let moves = try LibraryFiles.move(
            [url("Movie.mkv"), url("Movie.mp4")], to: url("Films"), onConflict: .keepBoth)

        #expect(moves.map(\.to) == [url("Films/Movie 2.mkv"), url("Films/Movie 2.mp4")])
        #expect(try names("Films") == ["Movie 2.mkv", "Movie 2.mp4", "Movie 2.srt", "Movie.mp4"])
        #expect(try SubtitleMatcher.matches(for: url("Films/Movie.mp4")).isEmpty)
    }

    // MARK: 删除与统计

    @Test func countsWhatAnOperationWillTouch() throws {
        try touch(
            "Movie.mkv", "Movie.mp4", "Movie.srt", "Movie.mkv.zh.srt", "Other.srt", "Films/a.mkv", "Films/Sub/b.mkv")

        let one = try LibraryFiles.counts(for: [url("Movie.mkv")])
        #expect(one.videos == 1 && one.subtitles == 1 && one.folders == 0)

        let all = try LibraryFiles.counts(for: [url("Movie.mkv"), url("Movie.mp4"), url("Films")])
        #expect(all.videos == 4 && all.subtitles == 2 && all.folders == 1)
    }

    @Test func deletingRemovesSubtitleGroupsAndFolders() throws {
        try touch("Movie.mkv", "Movie.mp4", "Movie.srt", "Movie.mkv.zh.srt", "Other.srt", "Films/a.mkv")

        #expect(try LibraryFiles.delete([url("Movie.mkv")]) == [url("Movie.mkv")])
        #expect(try names() == ["Films", "Movie.mp4", "Movie.srt", "Other.srt"])

        _ = try LibraryFiles.delete([url("Movie.mp4"), url("Films")])
        #expect(try names() == ["Other.srt"])
    }

    @Test func deletingTwoVideosThatShareASubtitleRemovesItOnce() throws {
        try touch("Movie.mkv", "Movie.mp4", "Movie.srt")

        _ = try LibraryFiles.delete([url("Movie.mkv"), url("Movie.mp4")])
        #expect(try names().isEmpty)
    }

    /// 同时选了文件夹和它里面的视频时，只按文件夹计数和删除，不重复计数，也不因视频已随文件夹删掉而报错。
    @Test func itemsInsideASelectedFolderAreHandledWithTheFolder() throws {
        try touch("Films/a.mkv", "Films/a.srt", "Films/b.mkv")

        let counts = try LibraryFiles.counts(for: [url("Films/a.mkv"), url("Films")])
        #expect(counts.videos == 2 && counts.subtitles == 0 && counts.folders == 1)
        #expect(try LibraryFiles.delete([url("Films/a.mkv"), url("Films")]) == [url("Films")])
        #expect(try names().isEmpty)
    }

    @Test func folderWithASubtitleExtensionIsNotPartOfTheVideosGroup() throws {
        try touch("Movie.mkv", "Movie.srt/Family.mp4", "Movie.zh.srt")

        #expect(try LibraryFiles.subtitles(for: url("Movie.mkv")) == [url("Movie.zh.srt")])
        let counts = try LibraryFiles.counts(for: [url("Movie.mkv")])
        #expect(counts.videos == 1 && counts.subtitles == 1 && counts.folders == 0)
        _ = try LibraryFiles.delete([url("Movie.mkv")])
        #expect(try names() == ["Movie.srt"])
        #expect(try names("Movie.srt") == ["Family.mp4"])
    }

    @Test func deleteRefusesWhenTheGroupChangedAfterConfirmation() throws {
        try touch("Movie.mkv")
        let confirmed = try LibraryFiles.counts(for: [url("Movie.mkv")])
        try touch("Movie.srt")

        #expect(throws: LibraryError.changedSinceConfirmation) {
            try LibraryFiles.delete([self.url("Movie.mkv")], confirmed: confirmed)
        }
        #expect(try names() == ["Movie.mkv", "Movie.srt"])
        #expect(try LibraryFiles.delete([url("Movie.mkv")], confirmed: (1, 1, 0)) == [url("Movie.mkv")])
    }

    /// 中途失败时前面已删的不恢复，错误照样抛给调用方，由调用方按磁盘现状清理记录。
    @Test func deleteStopsAtTheFirstFailure() throws {
        try touch("A.mkv", "A.srt", "C.mkv")

        #expect(throws: (any Error).self) {
            try LibraryFiles.delete([self.url("A.mkv"), self.url("Missing.mkv"), self.url("C.mkv")])
        }
        #expect(try names() == ["C.mkv"])
    }

    /// 字幕分组只跑和视频名相关的那几个视频；300 集的目录里选一半也要很快算完。
    @Test(.timeLimit(.minutes(1))) func groupingScalesWithUnrelatedVideos() throws {
        let episodes = (1...300).map { String(format: "Show E%03d", $0) }
        try touch("Show.mkv", "Show.mp4", "Show.srt", "Show.E001.srt")
        for episode in episodes { try touch("\(episode).mkv", "\(episode).srt") }

        let selected = episodes.prefix(150).map { url("\($0).mkv") }
        let counts = try LibraryFiles.counts(for: selected + [url("Show.mkv")])

        // `Show.mkv` 的两个字幕都和没选的 `Show.mp4` 共用，留在原地。
        #expect(counts.videos == 151 && counts.subtitles == 150)
        #expect(
            try LibraryFiles.subtitles(for: url("Show.mkv"), scope: [url("Show.mp4")]).map(\.lastPathComponent)
                == ["Show.E001.srt", "Show.srt"])
    }

    // MARK: 导入

    @Test func importedSubtitlesFollowTheirRenumberedVideo() throws {
        try touch("Source/Movie.mkv", "Source/Movie.zh.srt", "Library/Movie.mkv")

        let imported = try LibraryFiles.importFiles(
            [url("Source/Movie.zh.srt"), url("Source/Movie.mkv")], into: url("Library"))

        #expect(imported == [url("Library/Movie 2.zh.srt"), url("Library/Movie 2.mkv")])
        #expect(try names("Library") == ["Movie 2.mkv", "Movie 2.zh.srt", "Movie.mkv"])
        #expect(try names("Source") == ["Movie.mkv", "Movie.zh.srt"])
    }

    @Test func importKeepsTwinsAndLongerNamesTogether() throws {
        try touch(
            "Source/Movie.mkv", "Source/Movie.mp4", "Source/Movie.srt", "Source/Movie.Part2.mkv",
            "Source/Movie.Part2.srt", "Library/Movie.mp4")

        _ = try LibraryFiles.importFiles(
            ["Movie.mkv", "Movie.mp4", "Movie.srt", "Movie.Part2.mkv", "Movie.Part2.srt"].map { url("Source/" + $0) },
            into: url("Library"))

        #expect(
            try names("Library") == [
                "Movie 2.mkv", "Movie 2.mp4", "Movie 2.srt", "Movie.Part2.mkv", "Movie.Part2.srt", "Movie.mp4",
            ])
    }

    /// 单独导入撞名的字幕编成 `名称.N`。纯数字 tag 不算语言，仍归原视频，不会落到 `Movie 2.mkv` 名下。
    @Test func lonelySubtitleCollisionStaysWithItsVideo() throws {
        try touch("Library/Movie.mkv", "Library/Movie.srt", "Library/Movie 2.mkv")
        try touch("Source/Movie.srt", contents: "new")

        let imported = try LibraryFiles.importFiles([url("Source/Movie.srt")], into: url("Library"))

        #expect(imported == [url("Library/Movie.2.srt")])
        #expect(
            try SubtitleMatcher.matches(for: url("Library/Movie.mkv")).map(\.url.lastPathComponent)
                == ["Movie.2.srt", "Movie.srt"])
        #expect(try SubtitleMatcher.matches(for: url("Library/Movie 2.mkv")).isEmpty)
    }

    /// 从不同文件夹选了同名文件时，第二份照常编号，不让整批失败。
    @Test func importNumbersSameNamedSourcesFromDifferentFolders() throws {
        try touch("A/Movie.mkv", "A/Movie.zh.srt", "B/Movie.mkv", "B/Movie.zh.srt", "C/Movie.zh.srt")
        try mkdir("Library")

        let imported = try LibraryFiles.importFiles(
            ["A/Movie.mkv", "B/Movie.mkv", "A/Movie.zh.srt", "B/Movie.zh.srt", "C/Movie.zh.srt"].map(url),
            into: url("Library"))

        #expect(
            imported.map(\.lastPathComponent) == [
                "Movie.mkv", "Movie 2.mkv", "Movie.zh.srt", "Movie 2.zh.srt", "Movie.zh.2.srt",
            ])
    }

    /// 同名视频来自不同文件夹时，字幕跟同一个源文件夹里的视频编号，不管选择顺序、字幕 tag 是否相同。
    @Test func importKeepsSubtitlesWithTheVideoFromTheSameFolder() throws {
        try touch("A/Movie.mkv", "A/Movie.zh.srt", "A/Movie.srt", "B/Movie.mkv", "B/Movie.en.srt", "B/Movie.srt")
        try mkdir("Library")

        let tagged = try LibraryFiles.importFiles(
            ["A/Movie.mkv", "B/Movie.mkv", "A/Movie.zh.srt", "B/Movie.en.srt"].map(url), into: url("Library"))
        #expect(tagged.map(\.lastPathComponent) == ["Movie.mkv", "Movie 2.mkv", "Movie.zh.srt", "Movie 2.en.srt"])

        try FileManager.default.removeItem(at: url("Library"))
        try mkdir("Library")
        let reversed = try LibraryFiles.importFiles(
            ["A/Movie.mkv", "B/Movie.mkv", "B/Movie.srt", "A/Movie.srt"].map(url), into: url("Library"))
        #expect(reversed.map(\.lastPathComponent) == ["Movie.mkv", "Movie 2.mkv", "Movie 2.srt", "Movie.srt"])
    }

    @Test func failedImportRemovesThisBatchsCopies() throws {
        try touch("Source/A.mkv", "Library/Old.mkv")

        #expect(throws: (any Error).self) {
            try LibraryFiles.importFiles(
                [self.url("Source/A.mkv"), self.url("Source/Missing.mkv")], into: self.url("Library"))
        }
        #expect(try names("Library") == ["Old.mkv"])
    }

    @Test func importStagesOutsideTheLibraryAndReportsProgressUpToOne() throws {
        try touch("Library/Movie.mkv")
        try FileManager.default.createDirectory(at: url("Source"), withIntermediateDirectories: true)
        try Data(count: 1000).write(to: url("Source/Movie.mkv"))
        try Data(count: 3000).write(to: url("Source/Movie.srt"))

        var reports: [Double] = []
        let imported = try LibraryFiles.importFiles(
            [url("Source/Movie.mkv"), url("Source/Movie.srt")], into: url("Library"), staging: url("Staging/Now")
        ) { reports.append($0) }

        #expect(imported == [url("Library/Movie 2.mkv"), url("Library/Movie 2.srt")])
        #expect(try names("Library") == ["Movie 2.mkv", "Movie 2.srt", "Movie.mkv"])
        #expect(!reports.isEmpty && reports == reports.sorted() && reports.last == 1)
        #expect(try names("Staging/Now").isEmpty)
    }

    @Test func emptyFilesStillFinishAtFullProgress() throws {
        try touch("Source/Movie.mkv")
        try mkdir("Library")

        var reports: [Double] = []
        _ = try LibraryFiles.importFiles([url("Source/Movie.mkv")], into: url("Library"), staging: url("Staging/Now")) {
            reports.append($0)
        }

        #expect(reports.last == 1)
    }

    /// 拷完第一个文件时取消，本批在片库里和暂存目录里都什么都不留下。
    @Test func cancelledImportLeavesNothingBehind() async throws {
        try touch("Source/A.mkv", "Source/B.mkv", "Library/Old.mkv")
        let (sources, library, staging) = (
            [url("Source/A.mkv"), url("Source/B.mkv")], url("Library"), url("Staging/Now")
        )

        let task = Task {
            try LibraryFiles.importFiles(sources, into: library, staging: staging) { _ in
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }

        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try names("Library") == ["Old.mkv"])
        #expect(try names("Staging/Now").isEmpty)
        #expect(try names("Source") == ["A.mkv", "B.mkv"])
    }

    /// 拷完（进度到 1）才取消时，移进片库的阶段也要撤回整批。
    @Test func importCancelledAfterCopyingLeavesNothingBehind() async throws {
        try touch("Source/A.mkv", "Source/B.mkv", "Library/Old.mkv")
        let (sources, library, staging) = (
            [url("Source/A.mkv"), url("Source/B.mkv")], url("Library"), url("Staging/Now")
        )

        let task = Task {
            try LibraryFiles.importFiles(sources, into: library, staging: staging) { progress in
                if progress == 1 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }

        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try names("Library") == ["Old.mkv"])
    }

    // MARK: 按块拷贝

    /// 测试的源和目标在同一个卷上，带 COPYFILE_CLONE 会 clone、不回调；去掉它才走到跨卷时的按块拷贝。
    private static let chunked = COPYFILE_DATA | COPYFILE_EXCL

    private func writeLargeSource() throws -> (URL, Int) {
        let source = url("Source/Movie.mkv")
        let size = 8 << 20
        try mkdir("Source")
        try Data(repeating: 7, count: size).write(to: source)
        return (source, size)
    }

    @Test func chunkedCopyReportsProgressUpToTheFileSize() throws {
        let (source, size) = try writeLargeSource()

        var reports: [Int64] = []
        try FileCopy.copy(source, to: url("Copy.mkv"), flags: Self.chunked) { reports.append($0) }

        #expect(!reports.isEmpty && reports == reports.sorted() && reports.last == Int64(size))
        #expect(try Data(contentsOf: url("Copy.mkv")).count == size)
    }

    @Test func chunkedCopyStopsWhenCancelledMidFile() async throws {
        let (source, _) = try writeLargeSource()
        let (target, flags) = (url("Copy.mkv"), Self.chunked)

        let task = Task {
            try FileCopy.copy(source, to: target, flags: flags) { _ in withUnsafeCurrentTask { $0?.cancel() } }
        }

        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func copyErrorsMapToFileErrors() {
        let source = url("Movie.mkv")
        #expect((FileCopy.error(ENOSPC, source: source) as? CocoaError)?.code == .fileWriteOutOfSpace)
        #expect((FileCopy.error(ENOENT, source: source) as? CocoaError)?.code == .fileReadNoSuchFile)
        #expect((FileCopy.error(EIO, source: source) as? POSIXError)?.code == .EIO)

        let missing = #expect(throws: CocoaError.self) {
            try FileCopy.copy(self.url("Missing.mkv"), to: self.url("Copy.mkv"), flags: Self.chunked) { _ in }
        }
        #expect(missing?.code == .fileReadNoSuchFile)
    }

    @Test func interruptedImportsFromEarlierLaunchesAreRemoved() throws {
        try touch("Staging/Old/batch/0", "Staging/Now/batch/0")

        try LibraryFiles.removeInterruptedImports(in: url("Staging"), keeping: url("Staging/Now"))
        #expect(try names("Staging") == ["Now"])
        // 从没导入过、暂存目录不存在时什么都不做。
        try LibraryFiles.removeInterruptedImports(in: url("Missing"), keeping: url("Missing/Now"))
    }

    @Test func inboxFileMovesToTheRoot() throws {
        try touch("Inbox/Clip.mp4", "Clip.mp4")

        let moved = try LibraryFiles.moveFromInbox(url("Inbox/Clip.mp4"), documents: root)

        #expect(moved == url("Clip 2.mp4"))
        #expect(try names("Inbox").isEmpty)
        #expect(try names() == ["Clip 2.mp4", "Clip.mp4", "Inbox"])
    }

    @Test func rejectedFileIsDiscardedOnlyFromTheInbox() throws {
        try touch("Inbox/clip.mpg", "clip.mpg")

        try IncomingFile.discardRejected(url("Inbox/clip.mpg"), documents: root)
        try IncomingFile.discardRejected(url("clip.mpg"), documents: root)

        #expect(try names("Inbox").isEmpty)
        #expect(try names() == ["Inbox", "clip.mpg"])
    }

    // MARK: 正在播放

    @Test func playingVideoAndItsFoldersAreLocked() throws {
        try touch("Films/2024/Movie.mkv", "Films 2/Other.mkv")
        let playing = url("Films/2024/Movie.mkv")

        for locked in ["Films/2024/Movie.mkv", "Films/2024", "Films"] {
            #expect(throws: LibraryError.playing(playing), "\(locked)") {
                try LibraryFiles.ensureNotPlaying([self.url("Films 2/Other.mkv"), self.url(locked)], playing: playing)
            }
        }
        // 只是名字以它开头的兄弟不受影响。
        try LibraryFiles.ensureNotPlaying([url("Films 2"), url("Films/2024/Movie 2.mkv")], playing: playing)
        try LibraryFiles.ensureNotPlaying([url("Films")], playing: nil)
    }

    // MARK: 文件属性

    @Test func addedDateIsWhenTheFileEnteredItsFolder() throws {
        try touch("Downloads/Old.mkv")
        let old = Date(timeIntervalSince1970: 1_000_000_000)
        try FileManager.default.setAttributes(
            [.creationDate: old], ofItemAtPath: url("Downloads/Old.mkv").path(percentEncoded: false))
        try mkdir("Library")
        try FileManager.default.moveItem(at: url("Downloads/Old.mkv"), to: url("Library/Old.mkv"))

        let video = try LibraryVideo(file: VideoFile(url: url("Library/Old.mkv")), documents: root)

        #expect(video.added > old.addingTimeInterval(86_400))
    }

    @Test func detectsFilesThatChangedAfterListing() throws {
        try touch("Growing.mkv", contents: "part")
        let video = try LibraryVideo(file: VideoFile(url: url("Growing.mkv")), documents: root)
        #expect(!video.fileChanged())

        let handle = try FileHandle(forWritingTo: url("Growing.mkv"))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("more".utf8))
        try handle.close()
        #expect(video.fileChanged())

        try FileManager.default.removeItem(at: url("Growing.mkv"))
        #expect(video.fileChanged())
    }
}
