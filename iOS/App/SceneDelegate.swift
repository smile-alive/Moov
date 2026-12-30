import UIKit

/// 只回答可选方向，窗口仍由 SwiftUI 创建和管理。
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func supportedInterfaceOrientations(for windowScene: UIWindowScene) -> UIInterfaceOrientationMask {
        PlayerOrientation.supportedOrientations
    }
}
