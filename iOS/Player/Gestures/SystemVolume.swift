import AVFoundation
import MediaPlayer
import OSLog
import UIKit

/// 隐藏或移除 `MPVolumeView` 会让系统音量提示重新出现，因此只调低 `alpha`。
@MainActor
final class SystemVolume {
    var onChange: ((Double) -> Void)?

    private let volumeView = MPVolumeView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
    private let log = Logger(subsystem: "app.moov.Moov", category: "Gestures")
    private var observation: NSKeyValueObservation?

    init(host: UIView) {
        volumeView.alpha = 0.0001
        volumeView.isUserInteractionEnabled = false
        host.addSubview(volumeView)
        // KVO 可能在后台回调，闭包不能继承 `MainActor` 隔离。
        observation = AVAudioSession.sharedInstance().observe(\.outputVolume, options: [.new]) {
            @Sendable [weak self] _, change in
            guard let level = change.newValue else { return }
            Task { @MainActor in self?.onChange?(Double(level)) }
        }
    }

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
