import OSLog
import SwiftUI
import UIKit

/// 转屏只限制可选方向，不用 `requestGeometryUpdate` 指定方向。系统会一直保留指定的方向，
/// 而 iPhone Duo 内屏不接受方向请求，展开后撤不掉，界面就不再跟随设备。
@MainActor enum PlayerOrientation {
    private static let logger = Logger(subsystem: "app.moov.Moov", category: "orientation")
    /// 允许的方向须与 Info.plist 中的 `UISupportedInterfaceOrientations` 一致。
    private static let following: UIInterfaceOrientationMask =
        UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown

    /// iPad 窗口和 iPhone Duo 内屏不遵守应用声明的方向，限制方向只会让系统缩放应用。
    static func ignoresRequests(isRegularLayout: Bool) -> Bool {
        UIDevice.current.userInterfaceIdiom == .pad || isRegularLayout
    }

    private(set) static var supportedOrientations: UIInterfaceOrientationMask = following

    static var interfaceOrientation: UIInterfaceOrientation? { activeScene()?.effectiveGeometry.interfaceOrientation }

    /// 保持目标方向，设备转到同一方向后恢复跟随。
    static func rotate(toLandscape: Bool) {
        let target: UIInterfaceOrientationMask = toLandscape ? .landscape : .portrait
        hold(target) { target.contains($0) }
    }

    /// 用户离开期间可能转动过设备。保持离开时的方向，直到设备再次转动。
    static func restore(_ orientation: UIInterfaceOrientation) {
        // 已经限制方向时，回到前台不会偏离。
        guard orientation != .unknown, supportedOrientations == following else { return }
        let target = mask(forInterface: orientation)
        let current = mask(forDevice: UIDevice.current.orientation)
        guard current != target else { return }
        hold(target) { $0 != current }
    }

    static func lockToCurrent() {
        guard let interfaceOrientation else { return }
        locked = mask(forInterface: interfaceOrientation)
        updateSupported()
    }

    static func unlock() {
        locked = nil
        updateSupported()
    }

    static func release() {
        deviceObserver?.cancel()
        held = nil
        unlock()
    }

    /// 用户可能只旋转了播放界面，设备仍保持竖直。放开可选方向不会让界面转回去，空的方向请求才会。
    static func followDevice() {
        release()
        activeScene()?.requestGeometryUpdate(.iOS(interfaceOrientations: [])) { error in
            logger.error("orientation reset failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    nonisolated static func mask(forInterface orientation: UIInterfaceOrientation) -> UIInterfaceOrientationMask {
        switch orientation {
        case .portrait: .portrait
        case .portraitUpsideDown: .portraitUpsideDown
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        case .unknown: .allButUpsideDown
        @unknown default: .allButUpsideDown
        }
    }

    /// 设备与界面使用相反的横屏方向。设备向左横放时，界面方向为 `landscapeRight`。
    nonisolated static func mask(forDevice orientation: UIDeviceOrientation) -> UIInterfaceOrientationMask? {
        switch orientation {
        case .portrait: .portrait
        case .landscapeLeft: .landscapeRight
        case .landscapeRight: .landscapeLeft
        case .portraitUpsideDown, .faceUp, .faceDown, .unknown: nil
        @unknown default: nil
        }
    }

    /// 锁定期间保留 `held`，否则手机竖着时，解锁会让画面掉回竖屏。
    private static var held: UIInterfaceOrientationMask?
    private static var locked: UIInterfaceOrientationMask?
    private static var deviceObserver: Task<Void, Never>?

    private static func hold(
        _ target: UIInterfaceOrientationMask, until releases: @escaping (UIInterfaceOrientationMask) -> Bool
    ) {
        deviceObserver?.cancel()
        held = target
        updateSupported()
        deviceObserver = Task {
            for await _ in NotificationCenter.default.notifications(named: UIDevice.orientationDidChangeNotification) {
                guard !Task.isCancelled else { return }
                guard let device = mask(forDevice: UIDevice.current.orientation), releases(device) else { continue }
                held = nil
                return updateSupported()
            }
        }
    }

    private static func updateSupported() {
        let mask = locked ?? held ?? following
        guard mask != supportedOrientations, let scene = activeScene() else { return }
        supportedOrientations = mask
        for window in scene.windows {
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }

    private static func activeScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            logger.error("no window scene for orientation request")
            return nil
        }
        return scene
    }
}
