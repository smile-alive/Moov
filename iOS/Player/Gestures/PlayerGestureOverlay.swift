import SwiftUI
import UIKit

struct PlayerGestureOverlay: UIViewRepresentable {
    let model: PlayerModel

    init(model: PlayerModel) {
        self.model = model
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeUIView(context: Context) -> UIView {
        context.coordinator.view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.teardown()
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private enum PanMode {
            case ignored
            case scrub(startTime: Double)
            case brightness(start: Double)
            case volume(start: Double)
        }

        let view = UIView()
        private let model: PlayerModel
        private let brightness: ScreenBrightness
        private let volume: SystemVolume

        private let singleTap = UITapGestureRecognizer()
        private let doubleTap = UITapGestureRecognizer()
        /// 连续跳转期间，同侧单击直接累加，不等双击识别。
        private let skipTap = UITapGestureRecognizer()
        private let twoFingerDoubleTap = UITapGestureRecognizer()
        private let longPress = UILongPressGestureRecognizer()
        private let pan = UIPanGestureRecognizer()
        private let pinch = UIPinchGestureRecognizer()

        private var panLock = PanAxisLock()
        private var panMode: PanMode?
        private var panEdge: GestureEdge?
        private var volumeGestureEndedAt: TimeInterval?
        private var pinchLostFinger = false
        private var skipAccumulator = SkipAccumulator()
        private var skipTapTouch: (time: TimeInterval, direction: PlayerModel.SkipDirection)?
        private var resignActiveObserver: Task<Void, Never>?
        private var becomeActiveObserver: Task<Void, Never>?

        init(model: PlayerModel) {
            self.model = model
            view.backgroundColor = .clear
            brightness = ScreenBrightness(view: view)
            volume = SystemVolume(host: view)
            super.init()

            singleTap.addTarget(self, action: #selector(handleSingleTap))
            doubleTap.numberOfTapsRequired = 2
            doubleTap.addTarget(self, action: #selector(handleDoubleTap))
            skipTap.addTarget(self, action: #selector(handleSkipTap))
            twoFingerDoubleTap.numberOfTapsRequired = 2
            twoFingerDoubleTap.numberOfTouchesRequired = 2
            twoFingerDoubleTap.addTarget(self, action: #selector(handleTwoFingerDoubleTap))
            longPress.minimumPressDuration = 0.3
            longPress.allowableMovement = PanAxisLock.threshold
            longPress.addTarget(self, action: #selector(handleLongPress))
            pan.maximumNumberOfTouches = 1
            pan.addTarget(self, action: #selector(handlePan))
            pinch.addTarget(self, action: #selector(handlePinch))

            singleTap.require(toFail: doubleTap)
            for recognizer in [singleTap, doubleTap, skipTap, twoFingerDoubleTap, longPress, pan, pinch]
                as [UIGestureRecognizer]
            {
                recognizer.delegate = self
                view.addGestureRecognizer(recognizer)
            }

            volume.onChange = { [weak self] level in self?.systemVolumeChanged(level) }

            resignActiveObserver = Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(
                    named: UIApplication.willResignActiveNotification)
                {
                    self?.brightness.suspend()
                }
            }
            becomeActiveObserver = Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(
                    named: UIApplication.didBecomeActiveNotification)
                {
                    self?.brightness.resume()
                }
            }
        }

        func teardown() {
            resignActiveObserver?.cancel()
            becomeActiveObserver?.cancel()
            volume.onChange = nil
            brightness.restore()
        }

        /// 拖动和捏合只在手指移动时刷新提示，音量变化不能覆盖它们。
        private func systemVolumeChanged(_ level: Double) {
            if isActive(pinch) { return }
            switch panMode {
            case .scrub, .brightness, .volume:
                return
            case .ignored, nil:
                break
            }
            // 松手后仍可能收到音量滑动的最后一次回调，不能让它重设淡出时间。
            if let endedAt = volumeGestureEndedAt, ProcessInfo.processInfo.systemUptime - endedAt < 0.3 { return }
            model.systemVolumeChanged(to: level)
        }

        // MARK: 代理

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            if model.isLocked && recognizer !== singleTap { return false }
            if recognizer === pan, GestureZone.isInEdgeBand(touch.location(in: view), in: view.bounds.size) {
                return false
            }
            if recognizer === singleTap || recognizer === doubleTap || recognizer === skipTap {
                let third = GestureZone.third(of: touch.location(in: view).x, width: view.bounds.width)
                let continuation = skipAccumulator.continuation(in: third, at: touch.timestamp)
                guard recognizer === skipTap else { return continuation == nil }
                if let continuation { skipTapTouch = (touch.timestamp, continuation) }
                return continuation != nil
            }
            return true
        }

        /// 暂停或加载时让长按识别失败，以便手指停留后仍能滑动。
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            if recognizer === pan { return !isActive(longPress) }
            if recognizer === longPress { return !isActive(pan) && model.phase == .ready && model.isPlaying }
            return true
        }

        private func isActive(_ recognizer: UIGestureRecognizer) -> Bool {
            recognizer.state == .began || recognizer.state == .changed
        }

        // MARK: 点击

        @objc private func handleSingleTap() {
            model.handleSingleTap()
        }

        @objc private func handleSkipTap() {
            guard let (time, direction) = skipTapTouch else { return }
            skip(direction, at: time)
        }

        @objc private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            switch GestureZone.third(of: recognizer.location(in: view).x, width: view.bounds.width) {
            case .middle:
                model.togglePlayPause()
            case .left:
                skip(.backward)
            case .right:
                skip(.forward)
            }
        }

        /// 计时基准须与 `UITouch.timestamp` 一致。
        private func skip(
            _ direction: PlayerModel.SkipDirection, at time: TimeInterval = ProcessInfo.processInfo.systemUptime
        ) {
            // 无效跳转不能开始累加，否则同侧单击将无法切换控件。
            guard model.acceptsSkip(direction) else { return }
            let step = PlayerSettings.doubleTapSkipSeconds()
            let delta = Double(direction == .forward ? step : -step)
            let skipped = PlaybackPolicy.skippedSeconds(from: model.currentTime, by: delta, duration: model.duration)
            let total = skipAccumulator.register(direction, step: skipped, at: time)
            // 已经在片头或片尾时没有跳过任何内容，不显示「-0」。
            model.skip(direction, seconds: step, accumulatedTotal: total > 0 ? total : nil)
        }

        @objc private func handleTwoFingerDoubleTap() {
            model.restoreDefaultPictureMode()
        }

        // MARK: 长按

        @objc private func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
            switch recognizer.state {
            case .began:
                model.speedBoostBegan()
            case .ended, .cancelled, .failed:
                model.speedBoostEnded()
            default:
                break
            }
        }

        // MARK: 拖动

        @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
            switch recognizer.state {
            case .began, .changed:
                if recognizer.state == .began {
                    panLock = PanAxisLock()
                    panMode = nil
                }
                let translation = recognizer.translation(in: view)
                if panMode == nil {
                    guard let axis = panLock.update(translation: translation) else { return }
                    let mode = beginPan(axis, at: recognizer.location(in: view))
                    panMode = mode
                    switch mode {
                    case .scrub(let start):
                        panEdge = GestureEdge(
                            start: start, max: model.duration,
                            rearmDistance: 0.02 * min(model.duration, SeekGestureMath.maxSpan))
                    case .brightness(let start), .volume(let start):
                        panEdge = GestureEdge(start: start, max: 1, rearmDistance: 0.02)
                    case .ignored:
                        panEdge = nil
                    }
                }
                if let panMode { updatePan(panMode, translation: translation) }
            case .ended:
                endPan(commit: true)
            case .cancelled, .failed:
                endPan(commit: false)
            default:
                break
            }
        }

        private func beginPan(_ axis: PanAxisLock.Axis, at point: CGPoint) -> PanMode {
            switch axis {
            case .horizontal:
                guard model.canSkip, model.duration > 0 else { return .ignored }
                model.scrubBegan()
                return model.isScrubbing ? .scrub(startTime: model.currentTime) : .ignored
            case .vertical:
                switch GestureZone.half(of: point.x, width: view.bounds.width) {
                case .left:
                    return brightness.level.map { .brightness(start: $0) } ?? .ignored
                case .right:
                    return volume.level.map { .volume(start: $0) } ?? .ignored
                }
            }
        }

        private func updatePan(_ mode: PanMode, translation: CGPoint) {
            let size = view.bounds.size
            let dx = translation.x - panLock.origin.x
            // 按屏幕短边计算行程，竖屏时单次滑动也能调完整个范围。
            let levelSpan = min(size.width, size.height) * 0.6
            let dy = levelSpan > 0 ? Double((translation.y - panLock.origin.y) / levelSpan) : 0
            switch mode {
            case .ignored:
                break
            case .scrub(let startTime):
                let target = SeekGestureMath.target(
                    start: startTime, translation: dx, width: size.width, duration: model.duration)
                if model.isScrubbing { noteEdge(target, max: model.duration) }
                model.scrubChanged(to: target)
            case .brightness(let start):
                guard !model.isLocked else { return }
                let level = min(max(start - dy, 0), 1)
                noteEdge(level, max: 1)
                brightness.set(level)
                model.showBrightnessHUD(level)
            case .volume(let start):
                guard !model.isLocked else { return }
                let level = min(max(start - dy, 0), 1)
                noteEdge(level, max: 1)
                volume.set(level)
                model.showVolumeHUD(level)
            }
        }

        private func noteEdge(_ value: Double, max upper: Double) {
            if panEdge?.reached(value, max: upper) == true { model.boundaryReached() }
        }

        private func endPan(commit: Bool) {
            defer {
                panMode = nil
                panLock = PanAxisLock()
            }
            switch panMode {
            case .scrub:
                model.scrubEnded(commit: commit)
            case .volume:
                volumeGestureEndedAt = ProcessInfo.processInfo.systemUptime
                model.levelGestureEnded()
            case .brightness:
                model.levelGestureEnded()
            case .ignored, nil:
                break
            }
        }

        // MARK: 捏合

        @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
            switch recognizer.state {
            case .began, .changed:
                if recognizer.state == .began { pinchLostFinger = false }
                // 抬起一根手指时，中心点会跳到剩下那根手指上。
                guard recognizer.numberOfTouches == 2 else {
                    pinchLostFinger = true
                    return
                }
                let location = recognizer.location(in: view)
                // 手势层铺满全屏，画面从左上角开始，iPhone Duo 桌面姿态下只占折痕上方。
                let container = model.containerSize
                let anchor = CGPoint(x: location.x - container.width / 2, y: location.y - container.height / 2)
                if pinchLostFinger {
                    pinchLostFinger = false
                    recognizer.scale = 1
                    model.pinchResumed(at: anchor)
                }
                model.pinchChanged(scale: recognizer.scale, anchor: anchor)
            case .ended, .cancelled, .failed:
                model.pinchEnded()
            default:
                break
            }
        }
    }
}
