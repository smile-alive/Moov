import SwiftUI

/// 亮度图标。`sun.max.fill` 没有可变图层，光芒长短不能随数值变，
/// 所以照控制中心的样子自己画：亮度越高光芒越长，0 时只剩圆点。
struct SunGlyph: Shape {
    var level: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let core = side * 0.22
        let rayStart = side * 0.34
        let rayLength = side * 0.14 * min(max(level, 0), 1)
        var rays = Path()
        for index in 0..<8 {
            let angle = Double(index) * .pi / 4
            let direction = CGPoint(x: cos(angle), y: sin(angle))
            rays.move(to: CGPoint(x: center.x + direction.x * rayStart, y: center.y + direction.y * rayStart))
            rays.addLine(
                to: CGPoint(
                    x: center.x + direction.x * (rayStart + rayLength),
                    y: center.y + direction.y * (rayStart + rayLength)))
        }
        var path = Path(ellipseIn: CGRect(x: center.x - core, y: center.y - core, width: core * 2, height: core * 2))
        path.addPath(rays.strokedPath(StrokeStyle(lineWidth: side * 0.085, lineCap: .round)))
        return path
    }
}
