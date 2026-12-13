import SwiftUI

/// `design/app-icon/simple/play.svg` 的坐标已包含视觉居中的偏移。
struct PlayGlyphShape: Shape {
    static let launchCanvas: CGFloat = 240

    static let vertices = [CGPoint(x: 352.5, y: 267.6), CGPoint(x: 775.9, y: 512), CGPoint(x: 352.5, y: 756.4)]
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
