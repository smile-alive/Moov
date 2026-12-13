import UIKit

@MainActor
final class ScreenBrightness {
    private weak var view: UIView?
    /// 恢复亮度时视图可能已离开窗口，因此要保留原来的屏幕。
    private var changed: (screen: UIScreen, original: CGFloat)?

    init(view: UIView) {
        self.view = view
    }

    var level: Double? {
        (changed?.screen ?? view?.window?.windowScene?.screen).map { Double($0.brightness) }
    }

    func set(_ level: Double) {
        guard let screen = changed?.screen ?? view?.window?.windowScene?.screen else { return }
        if changed == nil { changed = (screen, screen.brightness) }
        screen.brightness = CGFloat(min(max(level, 0), 1))
    }

    func restore() {
        guard let changed else { return }
        changed.screen.brightness = changed.original
        self.changed = nil
    }
}
