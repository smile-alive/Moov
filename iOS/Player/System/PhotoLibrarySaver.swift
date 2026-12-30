import OSLog
import Photos
import UIKit

/// 只申请「添加照片」权限，Moov 不需要读取相册。
enum PhotoLibrarySaver {
    private static let log = Logger(subsystem: "app.moov.Moov", category: "Snapshot")

    static func save(_ image: CGImage) async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized else {
            log.notice("photo library access not granted: \(status.rawValue, privacy: .public)")
            return false
        }
        let photo = UIImage(cgImage: image)
        do {
            // 系统在后台队列执行这个闭包，继承主线程隔离会在运行时崩溃。
            try await PHPhotoLibrary.shared().performChanges { @Sendable in
                PHAssetChangeRequest.creationRequestForAsset(from: photo)
            }
            return true
        } catch {
            log.error("save to photos failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
