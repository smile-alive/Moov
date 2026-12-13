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

    fileprivate static let logger = Logger(subsystem: "dev.moov.app", category: "pip")

    @ObservationIgnored private let engine: AetherEngine
    @ObservationIgnored private var pip: AVPictureInPictureController?
    /// 同一视频源重复发布时，重建控制器会关闭正在播放的小窗。
    @ObservationIgnored private var hostedObject: ObjectIdentifier?
    @ObservationIgnored private var routeObservers = Set<AnyCancellable>()
    @ObservationIgnored private var possibleObserver: AnyCancellable?
    @ObservationIgnored private var suspended = false

    private var startsAutomatically: Bool { PlayerSettings.pictureInPictureOnLeave() }

    init(engine: AetherEngine) {
        self.engine = engine
        super.init()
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
        suspended = false
        // 释放控制器不一定会关闭画中画窗口。
        if pip?.isPictureInPictureActive == true { pip?.stopPictureInPicture() }
        drop()
    }

    /// 只关闭自动启动选项时，系统仍可能打开画中画。离开前台时需移除闲置的控制器。
    func sceneWillLeaveForeground() {
        pip?.canStartPictureInPictureAutomaticallyFromInline = startsAutomatically
        guard !startsAutomatically, !isActive, !suspended, !routeObservers.isEmpty else { return }
        suspended = true
        drop()
    }

    func sceneDidBecomeActive() {
        guard suspended else { return }
        suspended = false
        rebuild()
    }

    func toggle() {
        guard let pip else { return }
        if pip.isPictureInPictureActive {
            pip.stopPictureInPicture()
        } else {
            pip.startPictureInPicture()
        }
    }

    private func rebuild() {
        guard !suspended else { return }
        let layer = engine.nativePlayerLayer
        let source = layer == nil ? engine.softwarePiPSource : nil
        let host: ObjectIdentifier? = layer.map(ObjectIdentifier.init) ?? source.map(ObjectIdentifier.init)
        guard host != hostedObject || (host != nil && pip == nil) else { return }
        drop()
        hostedObject = host
        if let layer {
            pip = AVPictureInPictureController(playerLayer: layer)
        } else {
            pip = source?.makePictureInPictureController()
        }
        guard let pip else { return }
        pip.delegate = self
        pip.canStartPictureInPictureAutomaticallyFromInline = startsAutomatically
        possibleObserver = pip.publisher(for: \.isPictureInPicturePossible).sink { [weak self, weak pip] possible in
            Task { @MainActor in
                guard let self, let pip, pip === self.pip else { return }
                self.isPossible = possible
            }
        }
    }

    /// 只有软解时引擎才会自行清除 `pictureInPictureActive`。
    private func drop() {
        possibleObserver = nil
        pip?.delegate = nil
        pip = nil
        hostedObject = nil
        isPossible = false
        if isActive {
            isActive = false
            engine.pictureInPictureActive = false
        }
    }
}

// AVKit 在主线程调用代理方法，因此可以使用 `MainActor.assumeIsolated`。
extension PictureInPictureController: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerWillStartPictureInPicture(_ controller: AVPictureInPictureController) {
        MainActor.assumeIsolated {
            engine.pictureInPictureActive = true
            isActive = true
            onWillStart?()
        }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        MainActor.assumeIsolated {
            engine.pictureInPictureActive = false
            isActive = false
        }
    }

    nonisolated func pictureInPictureController(
        _ controller: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: any Error
    ) {
        MainActor.assumeIsolated {
            Self.logger.error("PiP failed to start: \(error.localizedDescription, privacy: .public)")
            engine.pictureInPictureActive = false
            isActive = false
        }
    }

    nonisolated func pictureInPictureController(
        _ controller: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(true)
    }
}
