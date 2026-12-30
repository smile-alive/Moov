import CoreGraphics

nonisolated enum LibraryGridLayout {
    /// iPhone Duo 内屏横放时内容宽约 856pt，超过 214 就排不下 4 列。
    static let minimumCellWidth: CGFloat = 210

    static func columnCount(width: CGFloat) -> Int {
        max(2, Int(width / minimumCellWidth))
    }
}
