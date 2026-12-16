import SwiftUI

/// iPhone Duo 半折时折痕两侧的分工。边距相对读取折痕的视图，直接用作各层的 `padding`。
struct FoldLayout: Equatable {
    /// 画面、字幕和提示所在区域。
    var video: EdgeInsets
    /// 控件所在区域。
    var controls: EdgeInsets
    /// 提示层所在区域。书本姿态下画面横跨折痕，提示放在控件一侧才不会被折痕挡住。
    var hud: EdgeInsets
    /// 折痕横贯屏幕：画面在上、控件在下。否则是书本姿态，控件挪到 trailing 一侧。
    var isTabletop: Bool

    /// 未折叠时各层铺满全屏。
    static let flat = FoldLayout(video: EdgeInsets(), controls: EdgeInsets(), hud: EdgeInsets(), isTabletop: false)

    /// 横向折痕对应桌面姿态，竖向折痕对应书本姿态。与容器不相交的折痕不影响布局。
    static func make(container: CGSize, folds: [CGRect]) -> FoldLayout? {
        let bounds = CGRect(origin: .zero, size: container)
        guard let fold = folds.first(where: { $0.intersects(bounds) }) else { return nil }
        if fold.width >= fold.height {
            let video = EdgeInsets(top: 0, leading: 0, bottom: max(0, container.height - fold.minY), trailing: 0)
            return FoldLayout(
                video: video,
                controls: EdgeInsets(top: max(0, fold.maxY), leading: 0, bottom: 0, trailing: 0),
                hud: video,
                isTabletop: true)
        }
        let controls = EdgeInsets(top: 0, leading: max(0, fold.maxX), bottom: 0, trailing: 0)
        return FoldLayout(video: EdgeInsets(), controls: controls, hud: controls, isTabletop: false)
    }

    @available(iOS 27.1, *)
    static func make(_ proxy: GeometryProxy) -> FoldLayout? {
        make(container: proxy.size, folds: proxy.reservedRegions(kind: .division).map(\.frame))
    }
}
