import OSLog
import SwiftUI
import UIKit

@MainActor enum PlayerOrientation {
    private static let logger = Logger(subsystem: "dev.moov.app", category: "orientation")
    /// 允许的方向须与 Info.plist 中的 `UISupportedInterfaceOrientations` 一致。
    private static let following: UIInterfaceOrientationMask =
        UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown

    /// iPad 窗口和 iPhone Duo 内屏都不遵守应用声明的方向，限制方向只会让系统缩放应用，所以不提供旋转和方向锁定。
    static func ignoresRequests(horizontal: UserInterfaceSizeClass?, vertical: UserInterfaceSizeClass?) -> Bool {
        UIDevice.current.userInterfaceIdiom == .pad || (horizontal == .regular && vertical == .regular)
    }

    private(set) static var supportedOrientations: UIInterfaceOrientationMask = following

    /// 旧请求的重试不能覆盖新的旋转目标。
    private static var generation = 0

    /// 设备转到目标方向前先限制可选方向，否则 UIKit 会立即转回设备方向。
    static func rotate(toLandscape: Bool) {
        guard let scene = activeScene() else { return }
        let target: UIInterfaceOrientationMask = toLandscape ? .landscape : .portrait
        setSupported(target, in: scene)
        generation += 1
        apply(target, generation: generation, retriesLeft: 5)
        stopWatchingDevice()
        deviceObserver = Task {
            for await _ in NotificationCenter.default.notifications(named: UIDevice.orientationDidChangeNotification) {
                deviceTurned(toward: target)
            }
        }
    }

    private static var deviceObserver: Task<Void, Never>?

    private static func deviceTurned(toward target: UIInterfaceOrientationMask) {
        if supportedOrientations == target {
            guard let device = mask(forDevice: UIDevice.current.orientation), target.contains(device) else {
                return
            }
            unlock()
        }
        stopWatchingDevice()
    }

    /// 锁定方向可能与旋转目标相同。若继续监听，设备转到目标方向时就会误解锁。
    private static func stopWatchingDevice() {
        deviceObserver?.cancel()
        deviceObserver = nil
    }

    static func lockToCurrent() {
        stopWatchingDevice()
        generation += 1
        guard let scene = activeScene() else { return }
        setSupported(mask(forInterface: scene.effectiveGeometry.interfaceOrientation), in: scene)
    }

    static func unlock() {
        guard let scene = activeScene() else { return }
        setSupported(following, in: scene)
    }

    static var interfaceOrientation: UIInterfaceOrientation? { activeScene()?.effectiveGeometry.interfaceOrientation }

    /// 开启竖排方向锁定后，系统可能让应用以竖屏返回前台。窗口方向可能还没更新，不能据此跳过恢复。
    static func restore(_ orientation: UIInterfaceOrientation) {
        guard orientation != .unknown else { return }
        generation += 1
        apply(mask(forInterface: orientation), generation: generation, retriesLeft: 5)
    }

    /// 用户可能只旋转了播放界面，设备仍保持竖直。
    static func followDevice() {
        stopWatchingDevice()
        unlock()
        generation += 1
        guard let mask = mask(forDevice: UIDevice.current.orientation) else { return }
        apply(mask, generation: generation, retriesLeft: 5)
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

    private static func apply(_ mask: UIInterfaceOrientationMask, generation: Int, retriesLeft: Int) {
        guard generation == Self.generation else { return }
        let allowed = mask.intersection(supportedOrientations)
        guard !allowed.isEmpty, let scene = activeScene() else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: allowed)) { error in
            let message = error.localizedDescription
            Task { @MainActor in
                // 导航转场期间 UIKit 可能拒绝旋转请求，等动画结束后再试。
                guard retriesLeft > 0 else {
                    logger.error("orientation request failed: \(message, privacy: .public)")
                    return
                }
                try? await Task.sleep(for: .milliseconds(300))
                apply(mask, generation: generation, retriesLeft: retriesLeft - 1)
            }
        }
    }

    private static func setSupported(_ mask: UIInterfaceOrientationMask, in scene: UIWindowScene) {
        guard mask != supportedOrientations else { return }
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
