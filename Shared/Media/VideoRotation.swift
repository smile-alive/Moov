import AVFoundation
import CoreImage

/// 竖拍视频按横向存储像素，靠轨道上的变换标记转正。引擎解码出的画面不带这个转动。
nonisolated enum VideoRotation {
    private static let context = CIContext()

    /// 返回顺时针 0、90、180 或 270 度。系统接口读不了 MKV 等容器，这些和读取失败都按 0 算。
    @concurrent static func read(_ url: URL) async -> Int {
        guard ["mov", "mp4", "m4v"].contains(url.pathExtension.lowercased()),
            let track = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first,
            let transform = try? await track.load(.preferredTransform)
        else { return 0 }
        return degrees(of: transform)
    }

    static func degrees(of transform: CGAffineTransform) -> Int {
        let quarterTurns = Int((atan2(transform.b, transform.a) / (.pi / 2)).rounded())
        return (quarterTurns + 4) % 4 * 90
    }

    /// 取帧接口的宽度指转正前的宽。转 90 或 270 度时换算，让转正后的宽等于 `upright`。取帧不会放大超过原片。
    /// 没算像素宽高比，遇到带旋转标记的变形宽银幕片源时再加。
    static func decodeWidth(upright: Int, width: Int, height: Int, degrees: Int) -> Int {
        guard degrees % 180 != 0, width > 0, height > 0 else { return upright }
        return Int((Double(upright) * Double(width) / Double(height)).rounded())
    }

    /// 引擎截到的帧可能已经转正。90 和 270 度时，只有横竖方向仍和片源一致才需要转。
    static func captureDegrees(
        _ degrees: Int, imageWidth: Int, imageHeight: Int, sourceWidth: Int, sourceHeight: Int
    ) -> Int {
        guard degrees % 180 != 0 else { return degrees }
        return (imageWidth > imageHeight) == (sourceWidth > sourceHeight) ? degrees : 0
    }

    static func upright(_ image: CGImage, degrees: Int) -> CGImage {
        let orientation: CGImagePropertyOrientation
        switch degrees {
        case 90: orientation = .right
        case 180: orientation = .down
        case 270: orientation = .left
        default: return image
        }
        let rotated = CIImage(cgImage: image).oriented(orientation)
        return context.createCGImage(rotated, from: rotated.extent, format: .RGBA8, colorSpace: image.colorSpace)
            ?? image
    }
}
