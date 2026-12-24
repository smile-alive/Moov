import Foundation
import Testing

@testable import Moov

/// 模拟器能通过 `#filePath` 直接读取仓库里的设计文件。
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

    @Test func iconCopySharesTheDesignPath() throws {
        let design = try Self.attribute("d", in: Self.text(Self.designSVG))
        #expect(try Self.attribute("d", in: Self.text("Moov/AppIcon.icon/Assets/play.svg")) == design)
    }

    /// SVG 里每段直线的端点也是圆角的切点。
    @Test func shapeReproducesDesignPath() throws {
        let d = try Self.attribute("d", in: Self.text(Self.designSVG))
        let numbers = d.split(whereSeparator: { !"0123456789.-".contains($0) }).compactMap { Double($0) }
        // 路径从 M 开始，随后交替出现圆弧 A 和直线 L。圆弧终点前有 5 个参数。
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
            // 右侧圆角的切点与理论值相差约 0.7，容差取 1。
            #expect(tangents.contains { abs($0.x - point.x) < 1 && abs($0.y - point.y) < 1 }, "\(point)")
        }
    }

    private static func rgb(iconColor: String) -> [Int] {
        iconColor.dropFirst("srgb:".count).split(separator: ",").prefix(3).map { Int((Double($0)! * 255).rounded()) }
    }

    private static func rgb(colorset name: String) throws -> [Int] {
        let root = try #require(json("Moov/Assets.xcassets/\(name).colorset/Contents.json") as? [String: Any])
        let colors = try #require(root["colors"] as? [[String: Any]])
        let entry = try #require(colors.first { $0["appearances"] == nil })
        let components = try #require((entry["color"] as? [String: Any])?["components"] as? [String: String])
        return try ["red", "green", "blue"].map { try #require(Int(components[$0]!.dropFirst(2), radix: 16)) }
    }

    @Test func emptyStateGradientMatchesIcon() throws {
        let icon = try #require(Self.json("Moov/AppIcon.icon/icon.json") as? [String: Any])
        let backgrounds = try #require(icon["fill-specializations"] as? [[String: Any]])
        let light = try #require(backgrounds.first { $0["appearance"] as? String != "dark" })
        let stops = try #require((light["value"] as? [String: Any])?["linear-gradient"] as? [String])
        #expect(try Self.rgb(colorset: "IconGradientTop") == Self.rgb(iconColor: stops[0]))
        #expect(try Self.rgb(colorset: "IconGradientBottom") == Self.rgb(iconColor: stops[1]))
    }
}
