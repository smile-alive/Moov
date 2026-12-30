import AVKit
import AetherEngine
import Combine
import Foundation
import OSLog
import Observation

@Observable @MainActor final class PictureInPictureController: NSObject {
    private(set) var isPossible = false
    private(set) var isActive = false
    @ObservationIgnored var onWillStart: (() -> Void)?

    fileprivate static let logger = Logger(subsystem: "app.moov.Moov", category: "pip")

    @ObservationIgnored private let engine: AetherEngine
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var pip: AVPictureInPictureController?
    /// 同一视频源重复发布时，重建控制器会关闭正在播放的小窗。
    @ObservationIgnored private var hostedObject: ObjectIdentifier?
    @ObservationIgnored private var routeObservers = Set<AnyCancellable>()
    @ObservationIgnored private var possibleObserver: AnyCancellable?
    @ObservationIgnored private var startWhenPossible = false

    private var startsAutomatically: Bool { PlayerSettings.pictureInPictureOnLeave(in: defaults) }

    init(engine: AetherEngine, defaults: UserDefaults = .standard) {
        self.engine = engine
        self.defaults = defaults
        super.init()
    }

    func windowStateChanged(isActive: Bool) {
        // 这个开关关着时，引擎进后台会释放画面，连小窗一起关掉，所以小窗打开期间要临时打开。
        engine.backgroundPlaybackEnabled = isActive || PlayerSettings.backgroundAudio(in: defaults)
        engine.pictureInPictureActive = isActive
        self.isActive = isActive
    }

    func sessionDidLoad() {
        routeObservers.removeAll()
        // `@Published` 在 `willSet` 中发出通知，等引擎赋值后再读取视频源。
        Publishers.Merge3(
            engine.$videoRoute.map { _ in () },
            engine.$currentAVPlayer.map { _ in () },
            engine.$softwarePiPSource.map { _ in () }
        )
        .sink { [weak self] in
            Task { @MainActor in self?.rebuild() }
        }
        .store(in: &routeObservers)
    }

    func sessionWillEnd() {
        routeObservers.removeAll()
        // 释放控制器不一定会关闭画中画窗口。
        if pip?.isPictureInPictureActive == true { pip?.stopPictureInPicture() }
        drop()
    }

    /// 手动启动还没完成就离开前台时，移除这个临时控制器，免得系统借它拉起小窗。
    func sceneWillLeaveForeground() {
        pip?.canStartPictureInPictureAutomaticallyFromInline = startsAutomatically
        guard !isActive else { return }
        releaseOnDemandController()
    }

    func toggle() {
        guard let pip else {
            guard hostedObject != nil else { return }
            startWhenPossible = true
            makeController()
            return
        }
        if pip.isPictureInPictureActive {
            pip.stopPictureInPicture()
        } else if pip.isPictureInPicturePossible {
            pip.startPictureInPicture()
        } else {
            startWhenPossible = true
        }
    }

    private func rebuild() {
        let layer = engine.nativePlayerLayer
        let source = layer == nil ? engine.softwarePiPSource : nil
        let host: ObjectIdentifier? = layer.map(ObjectIdentifier.init) ?? source.map(ObjectIdentifier.init)
        guard host != hostedObject || (host != nil && pip == nil && startsAutomatically) else { return }
        drop()
        hostedObject = host
        // 关闭自动启动时不常驻控制器：只要控制器存在，即使不允许自动启动，回到桌面时系统也会拉起画中画窗口，
        // 随后引擎在后台释放画面，窗口又关掉，看起来就是闪一下。此时等用户点按钮再创建。
        if startsAutomatically {
            makeController()
        } else {
            isPossible = host != nil
        }
    }

    private func makeController() {
        let layer = engine.nativePlayerLayer
        let made =
            layer.map(AVPictureInPictureController.init(playerLayer:))
            ?? engine.softwarePiPSource?.makePictureInPictureController()
        guard let made else {
            startWhenPossible = false
            return
        }
        pip = made
        made.delegate = self
        made.canStartPictureInPictureAutomaticallyFromInline = startsAutomatically
        // 控制器不是 `Sendable`，只带标识过去，回到主线程后再比对。
        let id = ObjectIdentifier(made)
        possibleObserver = made.publisher(for: \.isPictureInPicturePossible).sink { @Sendable [weak self] possible in
            Task { @MainActor [weak self] in
                guard let self, let pip = self.pip, ObjectIdentifier(pip) == id else { return }
                if self.startsAutomatically { self.isPossible = possible }
                if possible, self.startWhenPossible {
                    self.startWhenPossible = false
                    pip.startPictureInPicture()
                }
            }
        }
    }

    /// 关闭自动启动时，画中画结束后移除临时控制器，保留视频源以便下次手动启动。
    private func releaseOnDemandController() {
        guard !startsAutomatically else { return }
        possibleObserver = nil
        pip?.delegate = nil
        pip = nil
        startWhenPossible = false
    }

    /// 只有软解时引擎才会自行清除 `pictureInPictureActive`。
    private func drop() {
        possibleObserver = nil
        pip?.delegate = nil
        pip = nil
        startWhenPossible = false
        hostedObject = nil
        isPossible = false
        if isActive { windowStateChanged(isActive: false) }
    }
}

// AVKit 在主线程调用代理方法，因此可以使用 `MainActor.assumeIsolated`。
extension PictureInPictureController: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerWillStartPictureInPicture(_ controller: AVPictureInPictureController) {
        MainActor.assumeIsolated {
            windowStateChanged(isActive: true)
            onWillStart?()
        }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        MainActor.assumeIsolated {
            windowStateChanged(isActive: false)
            releaseOnDemandController()
        }
    }

    nonisolated func pictureInPictureController(
        _ controller: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: any Error
    ) {
        MainActor.assumeIsolated {
            Self.logger.error("PiP failed to start: \(error.localizedDescription, privacy: .public)")
            windowStateChanged(isActive: false)
            releaseOnDemandController()
        }
    }

    nonisolated func pictureInPictureController(
        _ controller: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(true)
    }
}
