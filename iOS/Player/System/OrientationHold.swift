import UIKit

/// 暂时保持的界面方向，以及设备转到什么方向时放开。参数和 `releases` 都用换算成界面的方向。
struct OrientationHold {
    let target: UIInterfaceOrientationMask
    let releases: (_ device: UIInterfaceOrientationMask) -> Bool

    /// 设备转到同一方向后放开。
    static func rotating(toLandscape: Bool) -> OrientationHold {
        let target: UIInterfaceOrientationMask = toLandscape ? .landscape : .portrait
        return OrientationHold(target: target) { target.contains($0) }
    }

    /// 设备再次转动后放开。方向未知，或设备就在离开时的方向上，不需要保持。
    static func restoring(
        _ orientation: UIInterfaceOrientation, device: UIInterfaceOrientationMask?
    ) -> OrientationHold? {
        guard orientation != .unknown else { return nil }
        let target = PlayerOrientation.mask(forInterface: orientation)
        guard device != target else { return nil }
        return OrientationHold(target: target) { $0 != device }
    }
}
