import CoreGraphics

nonisolated enum DisplayAspect {
    /// 播放页自己不转正画面。`presentationSize` 只在 AVPlayer 路径有值，用来判断系统有没有转正。
    static func onScreen(
        rotation: Int, width: Int, height: Int, pixelAspectRatio: Double, presentationSize: CGSize?
    ) -> CGFloat? {
        guard width > 0, height > 0 else { return nil }
        let coded = CGFloat(Double(width) * pixelAspectRatio / Double(height))
        guard rotation % 180 != 0, let size = presentationSize, size.width > 0, size.height > 0,
            (size.width > size.height) != (coded > 1)
        else { return coded }
        return 1 / coded
    }

    static func upright(rotation: Int, width: Int, height: Int, pixelAspectRatio: Double) -> CGFloat? {
        guard width > 0, height > 0 else { return nil }
        let coded = CGFloat(Double(width) * pixelAspectRatio / Double(height))
        return rotation % 180 != 0 ? 1 / coded : coded
    }
}
