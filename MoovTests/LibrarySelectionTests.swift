import Foundation
import Testing

@testable import Moov

struct LibrarySelectionTests {
    private let documents = URL(filePath: "/Documents", directoryHint: .isDirectory)

    private func url(_ path: String) -> URL { documents.appending(path: path) }

    /// 搜索词或目录内容变了：看不见的项从选择里去掉，免得被移动或删除。
    @Test func prunesItemsThatAreNoLongerSelectable() {
        let selection: Set = [url("Films/a.mkv"), url("b.mkv"), url("Shows")]
        let selectable: Set = [url("b.mkv"), url("Shows"), url("c.mkv")]

        #expect(LibrarySelection.pruned(selection, selectable: selectable) == [url("b.mkv"), url("Shows")])
    }

    @Test func dropsItemsWhoseFolderIsAlsoSelected() {
        let selection: Set = [url("Films"), url("Films/2024/a.mkv"), url("Films 2/b.mkv")]

        #expect(LibrarySelection.pruned(selection, selectable: selection) == [url("Films"), url("Films 2/b.mkv")])
    }

    @Test func removingDescendantsKeepsOrderAndToleratesTrailingSlashes() {
        let items = [
            url("Films/a.mkv"), url("b.mkv"), URL(filePath: "/Documents/Films/", directoryHint: .isDirectory),
            url("b.mkv"),
        ]

        #expect(LibrarySelection.removingDescendants(items) == [url("b.mkv"), items[2]])
    }

    /// 删除、改名后先从列表里拿掉的行：被删的项本身和被删文件夹里的项，同名前缀的兄弟文件夹不受影响。
    @Test func removingDropsRemovedItemsAndEverythingInsideRemovedFolders() {
        let rows = [url("a.mkv"), url("Films/b.mkv"), url("Films/2024/c.mkv"), url("Films 2/d.mkv"), url("Films")]
        let removed = [url("a.mkv"), URL(filePath: "/Documents/Films/", directoryHint: .isDirectory)]

        #expect(LibrarySelection.removing(removed, from: rows, url: { $0 }) == [url("Films 2/d.mkv")])
        #expect(LibrarySelection.removing([], from: rows, url: { $0 }) == rows)
    }
}
