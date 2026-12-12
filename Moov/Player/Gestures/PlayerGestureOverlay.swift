import SwiftUI
import UIKit

/// 一个 UIView 承载所有播放器手势 recognizer，共用一个 delegate。
/// 单击要等双击失败后才触发（控制栏切换约有 0.3 s 延迟，和系统播放器一致）。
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
        /// 双击跳过后的累加窗口内，同一侧的点击只交给它，不等双击识别，抬手就再加一档。
        private let skipTap = UITapGestureRecognizer()
        private let twoFingerDoubleTap = UITapGestureRecognizer()
        private let longPress = UILongPressGestureRecognizer()
        private let pan = UIPanGestureRecognizer()
        private let pinch = UIPinchGestureRecognizer()

        private var panLock = PanAxisLock()
        private var panMode: PanMode?
        /// 这次拖动有没有碰到范围两端（进度的开头或结尾、亮度或音量的 0% 或 100%）。
        private var panEdge: GestureEdge?
        private var volumeGestureEndedAt: TimeInterval?
        private var skipAccumulator = SkipAccumulator()
        /// 最近一次交给 skipTap 的触点；skipTap 触发时它正是这次点击自己的触点。
        private var skipTapTouch: (time: TimeInterval, direction: PlayerModel.SkipDirection)?
        private var backgroundObserver: Task<Void, Never>?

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

            // 亮度是系统级设置，App 不在前台时不能保持被改过的值。
            backgroundObserver = Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(
                    named: UIApplication.didEnterBackgroundNotification)
                {
                    self?.brightness.restore()
                }
            }
        }

        func teardown() {
            backgroundObserver?.cancel()
            volume.onChange = nil
            brightness.restore()
        }

        /// 物理音量键等外部变化。连续手势进行中浮层归手势管，音量手势自己 set 的值会从这里回来，
        /// 拖进度、亮度、捏合的浮层只在手指移动时刷新，被音量浮层换掉后不会自己回来。
        private func systemVolumeChanged(_ level: Double) {
            if isActive(pinch) { return }
            switch panMode {
            case .scrub, .brightness, .volume:
                return
            case .ignored, nil:
                break
            }
            // 音量手势最后一次 set 的回声可能在松手后才到，会把 0.5 秒的淡出重排成 1 秒。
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

        /// 长按和 pan 互斥，谁先开始，触点就归谁。
        /// model 会拒绝的长按（暂停、加载中、已结束）直接失败，触点留给 pan。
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

        /// `time` 用系统 uptime 时钟，和 `UITouch.timestamp` 一致。
        private func skip(
            _ direction: PlayerModel.SkipDirection, at time: TimeInterval = ProcessInfo.processInfo.systemUptime
        ) {
            // model 会拒绝时不能累加，因为打开的累加窗口会把之后 0.6 秒内同侧的单击都交给 skipTap。
            guard model.acceptsSkip(direction) else { return }
            let step = PlayerSettings.doubleTapSkipSeconds()
            let total = skipAccumulator.register(direction, step: step, at: time)
            model.skip(direction, seconds: step, accumulatedTotal: total)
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
                    // 回差取整个拖动范围的 2%（整屏宽度对应的进度跨度、亮度音量的 0...1）。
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
            // 向上拖是调高。按整屏高度算的话竖屏要拖约 870pt 才走完 0...1，一次拖不完；
            // 改按短边的 60% 算，横竖屏手感一致，一次拖动能从头拉到尾。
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

        /// 拖到头（进度的开头或结尾、亮度或音量的 0% 或 100%）时轻震一下，过程中不震。
        /// 只有手势走这里，进度条和物理音量键有系统自己的反馈。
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
                model.pinchChanged(scale: recognizer.scale)
            case .ended, .cancelled, .failed:
                model.pinchEnded()
            default:
                break
            }
        }
    }
}
