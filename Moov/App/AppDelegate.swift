import OSLog
import UIKit

/// SwiftUI 没有可变的方向限制，App 允许的方向从这里交给 UIKit；播放页锁定时 `PlayerOrientation` 会把它收窄。
final class AppDelegate: NSObject, UIApplicationDelegate {
    private static let log = Logger(subsystem: "dev.moov.app", category: "Library")

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // UIDevice.orientation 只在生成方向通知期间有值；离开播放页时要按它转回手机的方向。
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        // 上次导入中途被回收留下的暂存文件，不清理就一直占着空间。
        Task {
            do {
                try await OffMain.run { try LibraryFiles.removeInterruptedImports() }
            } catch {
                Self.log.error("couldn't remove interrupted imports: \(error, privacy: .public)")
            }
        }
        return true
    }

    /// shortcut: iOS 27 起废弃，替代的 UIWindowSceneDelegate.supportedInterfaceOrientations(for:) 只有 iOS 27+；部署目标升到 iOS 27 后换过去。
    func application(
        _ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        PlayerOrientation.supportedOrientations
    }
}
