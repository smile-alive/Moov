import OSLog
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    private static let log = Logger(subsystem: "app.moov.Moov", category: "Library")

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // 只有开启方向通知，退出播放页时才能读到设备方向。
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        Task {
            do {
                try await OffMain.run { try LibraryFiles.removeInterruptedImports() }
            } catch {
                Self.log.error("couldn't remove interrupted imports: \(error, privacy: .public)")
            }
        }
        return true
    }

    func application(
        _ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        if connectingSceneSession.role == .windowApplication {
            configuration.delegateClass = SceneDelegate.self
        }
        return configuration
    }
}
