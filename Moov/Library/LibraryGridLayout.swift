import CoreGraphics

enum LibraryGridLayout {
    static let minimumCellWidth: CGFloat = 220

    /// 列数取偶数，iPhone Duo 半折时折痕正好落在两列之间。
    static func columnCount(width: CGFloat) -> Int {
        max(2, Int(width / minimumCellWidth) / 2 * 2)
    }
}
