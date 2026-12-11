import UIKit

/// 滑动手势用的屏幕亮度。记住页面开始时的值，`restore()` 时还原。
@MainActor
final class ScreenBrightness {
    private weak var view: UIView?
    /// 连同原始值一起保存，因为 `restore()` 运行时 view 可能已经离开 window。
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
