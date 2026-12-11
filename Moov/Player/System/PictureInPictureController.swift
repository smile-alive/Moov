import AVKit
import AetherEngine
import Combine
import Foundation
import OSLog
import Observation

/// 两条引擎路线共用的画中画。
@Observable @MainActor final class PictureInPictureController: NSObject {
    private(set) var isPossible = false
    private(set) var isActive = false
    /// PlayerModel 在这里重置缩放。
    @ObservationIgnored var onWillStart: (() -> Void)?

    fileprivate static let logger = Logger(subsystem: "dev.moov.app", category: "pip")

    @ObservationIgnored private let engine: AetherEngine
    @ObservationIgnored private var pip: AVPictureInPictureController?
    /// `pip` 对应的 layer 或 source 的标识，避免无关的引擎发布把正在显示的窗口销毁。
    @ObservationIgnored private var hostedObject: ObjectIdentifier?
    @ObservationIgnored private var routeObservers = Set<AnyCancellable>()
    @ObservationIgnored private var possibleObserver: AnyCancellable?
    /// 关掉自动画中画后离开前台时撤掉了 controller，回到前台再建。
    @ObservationIgnored private var suspended = false

    /// 每次建 controller 和离开前台时现读，设置改了对已有的 controller 也生效。
    private var startsAutomatically: Bool { PlayerSettings.pictureInPictureOnLeave() }

    init(engine: AetherEngine) {
        self.engine = engine
        super.init()
    }

    func sessionDidLoad() {
        routeObservers.removeAll()
        // @Published 在 willSet 时触发，跳一次 Task，等引擎完成赋值后 rebuild() 再读取。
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
        // controller 在窗口还开着时被释放，不保证窗口会关闭。
        if pip?.isPictureInPictureActive == true { pip?.stopPictureInPicture() }
        drop()
    }

    /// 离开前台（含下拉控制中心）时调用。自动画中画按设置开关 canStartPictureInPictureAutomaticallyFromInline；
    /// 设置关掉、小窗又没在运行时，再把 controller 撤掉，因为这个属性没打开时系统也会自动拉起小窗，
    /// 原因没查清（内核不设置它），只关属性不能保证不拉起。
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

    /// 引擎只在软件路线上自己清除 `pictureInPictureActive`，所以这里也要清。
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

// AVKit 在主线程回调 delegate，所以这里用 assumeIsolated 是安全的。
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
