import CoreGraphics
import Testing

@testable import Moov

struct LibraryGridLayoutTests {
    @Test func columnCountFillsWidth() {
        // 首次布局前宽度为 0。
        #expect(LibraryGridLayout.columnCount(width: 0) == 2)
        // iPhone Duo 内屏竖放和横放。
        #expect(LibraryGridLayout.columnCount(width: 669) == 3)
        #expect(LibraryGridLayout.columnCount(width: 856) == 4)
        // iPad 窗口和 13 英寸 iPad 横屏。
        #expect(LibraryGridLayout.columnCount(width: 834) == 3)
        #expect(LibraryGridLayout.columnCount(width: 1376) == 6)
    }
}
