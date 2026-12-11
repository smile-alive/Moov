import AVFoundation
import MediaPlayer
import OSLog
import UIKit

/// 通过 `MPVolumeView` 里的 slider 读写系统输出音量。
/// view 必须留在 window 里（透明而不是 hidden），这样系统音量 HUD 也不会弹出；
/// 所以物理音量键的变化也从这里报告，由播放页显示自己的音量浮层。
@MainActor
final class SystemVolume {
    /// 系统输出音量变了（0...1），包括物理音量键和这里的 `set`。
    var onChange: ((Double) -> Void)?

    private let volumeView = MPVolumeView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
    private let log = Logger(subsystem: "dev.moov.app", category: "Gestures")
    private var observation: NSKeyValueObservation?

    init(host: UIView) {
        volumeView.alpha = 0.0001
        volumeView.isUserInteractionEnabled = false
        host.addSubview(volumeView)
        // KVO 不保证在主线程回调，所以闭包不能继承 init 的 MainActor 隔离。
        observation = AVAudioSession.sharedInstance().observe(\.outputVolume, options: [.new]) {
            @Sendable [weak self] _, change in
            guard let level = change.newValue else { return }
            Task { @MainActor in self?.onChange?(Double(level)) }
        }
    }

    /// 0...1；找不到 slider 时为 nil。
    var level: Double? { slider.map { Double($0.value) } }

    func set(_ level: Double) {
        slider?.value = Float(min(max(level, 0), 1))
    }

    private var slider: UISlider? {
        volumeView.layoutIfNeeded()
        let slider = volumeView.subviews.compactMap { $0 as? UISlider }.first
        if slider == nil { log.error("MPVolumeView has no UISlider; the volume gesture does nothing") }
        return slider
    }
}
