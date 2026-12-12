import Foundation
import Testing

@testable import Moov

/// 图标的三角形以 `design/app-icon/simple/play.svg` 为准，配色以 `Moov/AppIcon.icon/icon.json` 为准，
/// 这里核对 App 里从它们派生的副本。测试在模拟器里运行，能直接读仓库里的源文件。
struct AppIconAssetTests {
    private static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    private static func text(_ path: String) throws -> String {
        try String(contentsOf: root.appending(path: path), encoding: .utf8)
    }

    private static func json(_ path: String) throws -> Any {
        try JSONSerialization.jsonObject(with: Data(contentsOf: root.appending(path: path)))
    }

    private static func attribute(_ name: String, in svg: String) throws -> String {
        let match = try #require(svg.firstMatch(of: try Regex<(Substring, Substring)>("\(name)=\"([^\"]+)\"")))
        return String(match.1)
    }

    private static let designSVG = "design/app-icon/simple/play.svg"
    private static let launchSVG = "Moov/Assets.xcassets/LaunchGlyph.imageset/play.svg"
    private static let launchDarkSVG = "Moov/Assets.xcassets/LaunchGlyph.imageset/play-dark.svg"

    @Test func everyCopySharesTheDesignPath() throws {
        let design = try Self.attribute("d", in: Self.text(Self.designSVG))
        for path in ["Moov/AppIcon.icon/Assets/play.svg", Self.launchSVG, Self.launchDarkSVG] {
            #expect(try Self.attribute("d", in: Self.text(path)) == design, "\(path)")
        }
    }

    @Test func launchGlyphMatchesSplashCanvas() throws {
        for path in [Self.launchSVG, Self.launchDarkSVG] {
            let svg = try Self.text(path)
            #expect(try Self.attribute("width", in: svg) == "\(Int(PlayGlyphShape.launchCanvas))", "\(path)")
            #expect(try Self.attribute("height", in: svg) == "\(Int(PlayGlyphShape.launchCanvas))", "\(path)")
        }
    }

    /// SVG 里每段直线的两端就是圆角的切点，用 `PlayGlyphShape` 的顶点和半径算出切点，应和它们重合。
    @Test func shapeReproducesDesignPath() throws {
        let d = try Self.attribute("d", in: Self.text(Self.designSVG))
        let numbers = d.split(whereSeparator: { !"0123456789.-".contains($0) }).compactMap { Double($0) }
        // M x y, A r r 0 0 1 x y, L x y, A ..., L x y, A ...：取每段的终点。
        var endpoints = [CGPoint(x: numbers[0], y: numbers[1])]
        var index = 2
        var radii: [Double] = []
        while index < numbers.count {
            let isArc = endpoints.count % 2 == 1
            if isArc {
                radii.append(numbers[index])
                index += 5
            }
            endpoints.append(CGPoint(x: numbers[index], y: numbers[index + 1]))
            index += 2
        }
        #expect(radii.allSatisfy { $0 == PlayGlyphShape.cornerRadius })

        let vertices = PlayGlyphShape.vertices
        var tangents: [CGPoint] = []
        for (i, vertex) in vertices.enumerated() {
            for neighbor in [vertices[(i + 1) % 3], vertices[(i + 2) % 3]] {
                let dx = neighbor.x - vertex.x
                let dy = neighbor.y - vertex.y
                let length = (dx * dx + dy * dy).squareRoot()
                let previous = vertices[(i + 2) % 3]
                let next = vertices[(i + 1) % 3]
                let angle = abs(
                    atan2(next.y - vertex.y, next.x - vertex.x) - atan2(previous.y - vertex.y, previous.x - vertex.x))
                let corner = angle > .pi ? 2 * .pi - angle : angle
                let distance = PlayGlyphShape.cornerRadius / tan(corner / 2)
                tangents.append(CGPoint(x: vertex.x + dx / length * distance, y: vertex.y + dy / length * distance))
            }
        }
        for point in endpoints {
            // SVG 的切点坐标取了一位小数，右尖附近和理论值差约 0.7（1024 画布），所以容差取 1。
            #expect(tangents.contains { abs($0.x - point.x) < 1 && abs($0.y - point.y) < 1 }, "\(point)")
        }
    }

    // MARK: 配色

    /// `srgb:0.49020,0.72157,1.00000,1.00000` 转成 0~255 的 RGB。
    private static func rgb(iconColor: String) -> [Int] {
        iconColor.dropFirst("srgb:".count).split(separator: ",").prefix(3).map { Int((Double($0)! * 255).rounded()) }
    }

    private static func rgb(colorset name: String, dark: Bool = false) throws -> [Int] {
        let root = try #require(json("Moov/Assets.xcassets/\(name).colorset/Contents.json") as? [String: Any])
        let colors = try #require(root["colors"] as? [[String: Any]])
        let entry = try #require(colors.first { ($0["appearances"] != nil) == dark })
        let components = try #require((entry["color"] as? [String: Any])?["components"] as? [String: String])
        return try ["red", "green", "blue"].map { try #require(Int(components[$0]!.dropFirst(2), radix: 16)) }
    }

    private static func iconSpecializations() throws -> (background: [[String: Any]], glyph: [[String: Any]]) {
        let icon = try #require(json("Moov/AppIcon.icon/icon.json") as? [String: Any])
        let background = try #require(icon["fill-specializations"] as? [[String: Any]])
        let groups = try #require(icon["groups"] as? [[String: Any]])
        let layer = try #require((groups.first?["layers"] as? [[String: Any]])?.first)
        return (background, try #require(layer["fill-specializations"] as? [[String: Any]]))
    }

    private static func gradient(_ specializations: [[String: Any]], dark: Bool) throws -> [[Int]] {
        let entry = try #require(specializations.first { ($0["appearance"] as? String == "dark") == dark })
        let stops = try #require((entry["value"] as? [String: Any])?["linear-gradient"] as? [String])
        return stops.map(rgb(iconColor:))
    }

    @Test func emptyStateGradientMatchesIcon() throws {
        let light = try Self.gradient(Self.iconSpecializations().background, dark: false)
        #expect(try Self.rgb(colorset: "IconGradientTop") == light[0])
        #expect(try Self.rgb(colorset: "IconGradientBottom") == light[1])
    }

    @Test func launchBackgroundIsGradientMidpoint() throws {
        for dark in [false, true] {
            let stops = try Self.gradient(Self.iconSpecializations().background, dark: dark)
            let midpoint = zip(stops[0], stops[1]).map { Double($0 + $1) / 2 }
            let actual = try Self.rgb(colorset: "LaunchBackground", dark: dark)
            #expect(zip(actual, midpoint).allSatisfy { abs(Double($0) - $1) <= 1 }, "dark: \(dark)")
        }
    }

    @Test func darkLaunchGlyphUsesIconDarkForeground() throws {
        let glyph = try Self.iconSpecializations().glyph
        let dark = try #require(glyph.first { $0["appearance"] as? String == "dark" })
        let solid = try #require((dark["value"] as? [String: Any])?["solid"] as? String)
        let hex = Self.rgb(iconColor: solid).map { String(format: "%02X", $0) }.joined()
        #expect(try Self.attribute("fill", in: Self.text(Self.launchDarkSVG)) == "#\(hex)")
    }
}
