import CoreGraphics
import Testing

@testable import Moov

struct LibraryGridLayoutTests {
    @Test func columnCountIsAlwaysEven() {
        for width in stride(from: CGFloat(0), through: 2000, by: 37) {
            let count = LibraryGridLayout.columnCount(width: width)
            #expect(count >= 2)
            #expect(count % 2 == 0)
        }
    }

    @Test func innerDisplayWidths() {
        #expect(LibraryGridLayout.columnCount(width: 669) == 2)
        #expect(LibraryGridLayout.columnCount(width: 880) == 4)
    }
}
