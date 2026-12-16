import UIKit

@MainActor
final class ScreenBrightness {
    private weak var view: UIView?
    /// 恢复亮度时视图可能已离开窗口，因此要保留原来的屏幕。
    private var changed: (screen: UIScreen, original: CGFloat)?
    /// 离开前台时让出的播放器亮度，回来后重新设置。
    private var suspended: (screen: UIScreen, original: CGFloat, level: CGFloat)?

    init(view: UIView) {
        self.view = view
    }

    /// iPhone Duo 开合后窗口会换到另一块屏幕，亮度要读写当前所在的屏幕。
    private var currentScreen: UIScreen? { view?.window?.windowScene?.screen ?? changed?.screen }

    var level: Double? {
        currentScreen.map { Double($0.brightness) }
    }

    func set(_ level: Double) {
        guard let screen = currentScreen else { return }
        if let changed, changed.screen !== screen { restore() }
        if changed == nil { changed = (screen, screen.brightness) }
        screen.brightness = CGFloat(min(max(level, 0), 1))
    }

    /// 进入后台后系统不再接受亮度修改，要在失去活跃状态时就还原。
    func suspend() {
        guard let changed else { return }
        let level = changed.screen.brightness
        restore()
        suspended = (changed.screen, changed.original, level)
    }

    func resume() {
        guard let suspended else { return }
        self.suspended = nil
        // 离开期间用户在控制中心调过亮度，以用户的新设置为准。
        guard abs(suspended.screen.brightness - suspended.original) < 0.01 else { return }
        changed = (suspended.screen, suspended.original)
        suspended.screen.brightness = suspended.level
    }

    func restore() {
        suspended = nil
        guard let changed else { return }
        changed.screen.brightness = changed.original
        self.changed = nil
    }
}
