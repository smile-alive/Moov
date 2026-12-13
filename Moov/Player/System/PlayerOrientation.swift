import OSLog
import UIKit

/// 界面方向。整个 App 跟随设备方向；进入播放页时按视频方向转一次，锁定时固定在锁定那一刻的方向。
/// App 允许的方向是 `supportedOrientations`，由 `AppDelegate` 交给 UIKit。
@MainActor enum PlayerOrientation {
    private static let logger = Logger(subsystem: "dev.moov.app", category: "orientation")
    /// 与 Info.plist 的 UISupportedInterfaceOrientations 一致。
    private static let following: UIInterfaceOrientationMask = .allButUpsideDown

    /// App 当前允许的方向；锁定时只剩一个。
    private(set) static var supportedOrientations: UIInterfaceOrientationMask = following

    /// 每次换方向目标都递增，避免旧请求的重试覆盖新请求。
    private static var generation = 0

    /// 只请求不收窄允许的方向，UIKit 会马上转回手机的方向；所以先收窄，等手机真的转到目标方向再恢复跟随。
    static func rotate(toLandscape: Bool) {
        guard let scene = activeScene() else { return }
        let target: UIInterfaceOrientationMask = toLandscape ? .landscape : .portrait
        setSupported(target, in: scene)
        generation += 1
        apply(target, generation: generation, retriesLeft: 5)
        stopWatchingDevice()
        deviceObserver = NotificationCenter.default.addObserver(
            forName: UIDevice.orientationDidChangeNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { deviceTurned(toward: target) }
        }
    }

    private static var deviceObserver: (any NSObjectProtocol)?

    /// 允许的方向已被锁定、解锁或离开播放页改掉时，只停止监听。
    private static func deviceTurned(toward target: UIInterfaceOrientationMask) {
        if supportedOrientations == target {
            guard let device = mask(forDevice: UIDevice.current.orientation), target.contains(device) else {
                return
            }
            unlock()
        }
        stopWatchingDevice()
    }

    /// 锁定和离开播放页后，旋转按钮留下的等待不再有效。锁定的方向可能恰好等于旋转目标，
    /// 不停掉的话手机转到那个方向时会被当成旋转完成而解锁，界面却还显示已锁定。
    private static func stopWatchingDevice() {
        if let deviceObserver { NotificationCenter.default.removeObserver(deviceObserver) }
        deviceObserver = nil
    }

    /// 锁定后允许的方向收成界面当前方向，转动手机不再旋转；还在重试的方向请求作废。
    static func lockToCurrent() {
        stopWatchingDevice()
        generation += 1
        guard let scene = activeScene() else { return }
        setSupported(mask(forInterface: scene.effectiveGeometry.interfaceOrientation), in: scene)
    }

    /// 解锁后恢复跟随设备。允许的方向变宽后 UIKit 会转到设备当前方向。
    static func unlock() {
        guard let scene = activeScene() else { return }
        setSupported(following, in: scene)
    }

    /// 界面当前方向；没有 window scene 时为 nil。
    static var interfaceOrientation: UIInterfaceOrientation? { activeScene()?.effectiveGeometry.interfaceOrientation }

    /// 回到前台（含从画中画恢复）后转回离开时的方向，因为「竖排方向锁定」开着时，系统按竖屏把 App 带回来。
    /// 方向没变时请求也无害，所以不先比较，免得读到系统还没更新的 geometry。
    /// 锁定期间允许的方向只有锁定那一个，`apply` 会丢掉别的方向，锁定的方向保持不变。
    static func restore(_ orientation: UIInterfaceOrientation) {
        guard orientation != .unknown else { return }
        generation += 1
        apply(mask(forInterface: orientation), generation: generation, retriesLeft: 5)
    }

    /// 离开播放页时解除锁定，再转到手机的物理方向。播放时可能用切换按钮转过，手机却一直竖着拿。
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

    /// 设备向左横放时 Home 一侧在右，界面是 landscapeRight，两者左右相反。
    /// 平放、倒置和未知时为 nil，因为不知道该转到哪个方向。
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
        // 锁定期间只允许一个方向，别的方向请求必然被拒，不发。
        let allowed = mask.intersection(supportedOrientations)
        guard !allowed.isEmpty, let scene = activeScene() else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: allowed)) { error in
            let message = error.localizedDescription
            Task { @MainActor in
                // 导航 push 或 pop 动画期间，UIKit 只接受当前方向、拒绝其他方向
                // （模拟器里见过本地文件在 push 结束前就已就绪的情况），所以稍后重试。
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
