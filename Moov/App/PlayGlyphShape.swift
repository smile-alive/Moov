import SwiftUI

/// App 图标前景的圆角播放三角，和 `design/app-icon/simple/play.svg` 同一份几何，`AppIconAssetTests` 核对两边一致。
/// 坐标在 1024 画布上，画进任意正方形时按边长缩放，三角在画布里的位置（含视觉居中的偏移）保持不变。
struct PlayGlyphShape: Shape {
    /// 启动图 `LaunchGlyph` 的边长，开场动画的镂空要和它重合。
    static let launchCanvas: CGFloat = 240

    /// 三条直边延长后的交点，依次为上角、右尖、下角。
    static let vertices = [CGPoint(x: 352.5, y: 267.6), CGPoint(x: 775.9, y: 512), CGPoint(x: 352.5, y: 756.4)]
    /// 每个角都是和两条边相切的圆弧。
    static let cornerRadius: CGFloat = 66

    func path(in rect: CGRect) -> Path {
        let unit = rect.width / 1024
        func point(_ p: CGPoint) -> CGPoint {
            CGPoint(x: rect.minX + p.x * unit, y: rect.minY + p.y * unit)
        }
        let corners = Self.vertices.map(point)
        var path = Path()
        // 从左边中点出发，保证第一段圆弧前有一段直边。
        path.move(to: CGPoint(x: corners[0].x, y: (corners[0].y + corners[2].y) / 2))
        for index in corners.indices {
            path.addArc(
                tangent1End: corners[index], tangent2End: corners[(index + 1) % corners.count],
                radius: Self.cornerRadius * unit)
        }
        path.closeSubpath()
        return path
    }
}
