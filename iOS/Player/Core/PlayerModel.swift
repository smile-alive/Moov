import AVFoundation
import AetherEngine
import Combine
import OSLog
import SwiftUI

/// SwiftUI 可能丢弃刚创建的实例，因此在 `start()` 中订阅事件、启动计时器。
@Observable @MainActor
final class PlayerModel {
    enum Panel: String, Identifiable {
        case subtitles, audio
        var id: String { rawValue }
    }
    enum HUD: Equatable {
        case speed  // 固定 2x
        case volume(Double)  // 0...1
        case brightness(Double)  // 0...1
        case skip(direction: SkipDirection, totalSeconds: Int)
        case seek(target: Double, delta: Double)  // 秒
        case playPause(wasPlaying: Bool)  // 切换前的状态，仅在控件隐藏时显示
        case zoom(PictureMode, scale: CGFloat)
        case snapshot(CGImage?)  // nil 表示保存失败
    }
    enum PictureMode { case fit, fill, custom }

    let engine: AetherEngine
    let file: VideoFile
    let subtitles: SubtitleModel
    let pictureInPicture: PictureInPictureController

    private(set) var phase: PlayerPhase = .idle
    private(set) var isPlaying = false {
        didSet { UIApplication.shared.isIdleTimerDisabled = isPlaying }
    }
    private(set) var isBuffering = false
    var isWaiting: Bool { phase == .idle || phase == .loading || isBuffering }
    var transportShown: Bool { controlsVisible && !isLocked && !isScrubbing }
    private(set) var duration: Double = 0
    private(set) var currentTime: Double = 0
    var videoAspect: CGFloat? {
        DisplayAspect.onScreen(
            rotation: videoRotation, width: sourceSize.width, height: sourceSize.height,
            pixelAspectRatio: sourceSize.pixelAspectRatio, presentationSize: presentationSize)
    }
    /// 拖动预览框的比例。预览帧总是转正的，播放画面不一定。
    var previewAspect: CGFloat? {
        DisplayAspect.upright(
            rotation: videoRotation, width: sourceSize.width, height: sourceSize.height,
            pixelAspectRatio: sourceSize.pixelAspectRatio)
    }
    private(set) var videoRotation = 0
    private var sourceSize = (width: 0, height: 0, pixelAspectRatio: 1.0)
    private var presentationSize: CGSize?
    private(set) var mediaInfo: [MediaInfoRow] = []
    private(set) var audioTracks: [TrackInfo] = []
    private(set) var activeAudioTrackID: Int?
    private(set) var isScrubbing = false
    private(set) var isSpeedBoosted = false
    private(set) var isSavingSnapshot = false
    /// 倍速菜单直接绑定。长按 2 倍速期间只记下选择，松手后再按它播放。
    var playbackRate: Float = 1 {
        didSet {
            restartAutoHideIfVisible()
            if !isSpeedBoosted { engine.setRate(playbackRate) }
        }
    }
    var canSeek: Bool {
        switch phase {
        case .ready: engine.canSeek
        case .ended: seekableAtEnd
        case .idle, .loading, .failed: false
        }
    }

    private(set) var controlsVisible = false
    private(set) var isLocked = false
    private(set) var unlockHintVisible = false
    var presentedPanel: Panel? {
        didSet { presentedPanel == nil ? scheduleAutoHide() : autoHideTask?.cancel() }
    }
    private(set) var hud: HUD?
    private(set) var boundaryBumps = 0
    /// 重试可能在一次界面更新内再次失败。用计数触发反馈，`phase` 相同也能振动。
    private(set) var playbackFailures = 0
    private(set) var zoomScale = ZoomPolicy.fitScale
    /// 画面中心相对容器中心的位移。
    private(set) var zoomOffset = CGSize.zero
    var bottomControlsHeight: CGFloat = 0
    var topControlsHeight: CGFloat = 0
    /// iPhone Duo 半折时画面与控件分到折痕两侧，其余情况为 nil。
    /// 桌面姿态下控件区在画面下方，隐藏控件只会留下一块黑屏，所以控件常驻。
    var foldLayout: FoldLayout? {
        didSet {
            guard foldLayout?.isTabletop != oldValue?.isTabletop else { return }
            if foldLayout?.isTabletop == true { showControls() } else { restartAutoHideIfVisible() }
        }
    }

    /// 桌面姿态下控件在折痕另一侧，字幕不用让位。
    var controlsCoverSubtitles: Bool { controlsVisible && foldLayout?.isTabletop != true }

    /// 书本姿态下字幕要挪到控件那一侧，返回需要让出的左侧宽度。
    var bookFoldLeading: CGFloat {
        guard let foldLayout, !foldLayout.isTabletop else { return 0 }
        return foldLayout.controls.leading
    }

    @ObservationIgnored private let store: PlaybackStore
    @ObservationIgnored private var record: PlaybackRecord?
    @ObservationIgnored private var subscriptions = Set<AnyCancellable>()
    /// 加载或关闭时递增，防止旧任务操作共享引擎。
    @ObservationIgnored private var loadGeneration = 0
    @ObservationIgnored private var autoHideTask: Task<Void, Never>?
    @ObservationIgnored private var hudTask: Task<Void, Never>?
    @ObservationIgnored private var unlockHintTask: Task<Void, Never>?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var restoreTask: Task<Void, Never>?
    @ObservationIgnored private var snapshotTask: Task<Void, Never>?
    @ObservationIgnored private var scrubOrigin: Double = 0
    @ObservationIgnored private var lastScrubSeek: ContinuousClock.Instant?
    @ObservationIgnored private var didSeekWhileScrubbing = false
    @ObservationIgnored private var pinchStart: (scale: CGFloat, offset: CGSize, anchor: CGPoint)?
    @ObservationIgnored private var pinchSnap = PinchSnap(startingIn: .fit)
    @ObservationIgnored private var leafSessionActive = false
    /// 精确 seek 完成前，时钟仍可能报告旧位置。
    @ObservationIgnored private var landingTarget: Double?
    private(set) var containerSize: CGSize = .zero
    /// 切换音轨或回到前台时，页面仍处于 `.ready` 或 `.ended`，引擎会短暂把进度和时长置零。
    @ObservationIgnored private var engineIsLoading = false
    @ObservationIgnored private var seekableAtEnd = false
    /// 片尾跳转重载时保持目标位置，忽略 `stop()` 发布的零值。
    @ObservationIgnored private var holdsTimeline = false
    /// `stop()` 会清除用户选中的音轨，重载时按流索引恢复。
    @ObservationIgnored private var chosenAudioTrackID: Int?

    private let log = Logger(subsystem: "app.moov.Moov", category: "Player")

    /// 150 毫秒是估算值。调整间隔前先在真机测量每秒能完成的 seek 次数。
    private static let scrubSeekInterval: Duration = .milliseconds(150)
    private static let autoHideDelay: Duration = .seconds(3)
    private static let hudFadeDelay: Duration = .milliseconds(500)
    private static let snapshotHUDDuration: Duration = .milliseconds(1500)
    private static let skipHUDDelay: Duration = .milliseconds(600)
    private static let volumeKeyHUDDelay: Duration = .seconds(1)
    private static let unlockHintDuration: Duration = .seconds(3)
    private static let saveInterval: Duration = .seconds(5)
    /// 与系统播放器一致。引擎播放视频时最高支持 2 倍。
    static let playbackRates: [Float] = [0.5, 1, 1.25, 1.5, 2]
    private static let boostRate: Float = 2

    init(engine: AetherEngine, file: VideoFile, store: PlaybackStore) {
        self.engine = engine
        self.file = file
        self.store = store
        subtitles = SubtitleModel(engine: engine)
        pictureInPicture = PictureInPictureController(engine: engine)
        pictureInPicture.onWillStart = { [weak self] in self?.resetZoom() }
    }

    var pictureMode: PictureMode { pictureMode(of: zoomScale, in: containerSize) }

    /// 折叠屏内屏横竖都是 regular 尺寸类，只能按画面区域的宽高判断横屏。
    var isLandscape: Bool { containerSize.width > containerSize.height }

    /// 书本姿态下控件只占半屏，按竖屏的间距排列。
    var hasWideControls: Bool { isLandscape && foldLayout?.isTabletop != false }

    var canSkip: Bool { canSeek && !isLocked }

    func acceptsSkip(_ direction: SkipDirection) -> Bool {
        !isLocked
            && PlaybackPolicy.acceptsSkip(direction, phase: phase, canSeek: canSeek, reloadingAfterEnd: holdsTimeline)
    }

    private func pictureMode(of scale: CGFloat, in container: CGSize) -> PictureMode {
        if ZoomPolicy.isClose(scale, to: ZoomPolicy.fitScale) { return .fit }
        if ZoomPolicy.isClose(scale, to: fillScale(in: container)) { return .fill }
        return .custom
    }

    // MARK: 生命周期

    func start() async {
        guard phase == .idle else { return }
        subscribe()
        let record = store.record(for: file)
        self.record = record
        startSaveLoop()
        await load(from: ResumePolicy.startPosition(saved: record.position, duration: record.duration))
    }

    func close() {
        guard phase != .idle else { return }
        loadGeneration += 1
        speedBoostEnded()
        savePosition(currentTime)
        endLeafSessions()
        for task in [autoHideTask, hudTask, unlockHintTask, saveTask, restoreTask, snapshotTask] { task?.cancel() }
        subscriptions.removeAll()
        engine.stop()
        phase = .idle
        isPlaying = false
    }

    func replay() async {
        guard phase == .ended else { return }
        await load(from: 0)
    }

    func retry() async {
        guard case .failed = phase, let record else { return }
        await load(from: ResumePolicy.startPosition(saved: record.position, duration: record.duration))
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .background:
            savePosition(currentTime)
            pictureInPicture.sceneWillLeaveForeground()
        case .inactive:
            speedBoostEnded()
            pictureInPicture.sceneWillLeaveForeground()
        case .active:
            restoreAfterBackgroundTeardown()
        @unknown default:
            break
        }
    }

    // MARK: 播放控制

    func togglePlayPause() {
        guard !isLocked else { return }
        restartAutoHideIfVisible()
        switch phase {
        case .ended:
            Task { await replay() }
        case .ready:
            if !controlsVisible {
                showHUD(.playPause(wasPlaying: isPlaying), clearAfter: Self.hudFadeDelay)
                AccessibilityNotification.Announcement(
                    isPlaying ? String(localized: "Pause") : String(localized: "Play")
                ).post()
            }
            // 引擎在 seek 期间忽略 `togglePlayPause()`，`play()` 和 `pause()` 仍然有效。
            // 落地前不会发布新状态，要自己更新 `isPlaying`，否则连点两次都会当成暂停。
            if engine.state == .seeking {
                let play = !isPlaying
                if play { engine.play() } else { engine.pause() }
                playingChanged(to: play)
            } else {
                // 不按 `isPlaying` 判断，引擎读的是 AVPlayer 的实时状态。
                engine.togglePlayPause()
            }
        case .idle, .loading, .failed:
            break
        }
    }

    /// 连续跳转从上次目标继续累加，`accumulatedTotal` 只用于显示。
    func skip(_ direction: SkipDirection, seconds: Int, accumulatedTotal: Int?) {
        guard acceptsSkip(direction) else { return }
        restartAutoHideIfVisible()
        let delta = Double(direction == .forward ? seconds : -seconds)
        commitSeek(to: PlaybackPolicy.skipTarget(from: currentTime, by: delta, duration: duration))
        if let accumulatedTotal {
            showHUD(.skip(direction: direction, totalSeconds: accumulatedTotal), clearAfter: Self.skipHUDDelay)
        }
    }

    func selectAudioTrack(id: Int) {
        restartAutoHideIfVisible()
        chosenAudioTrackID = id
        engine.selectAudioTrack(index: id)
    }

    // MARK: 拖动进度

    func scrubBegan() {
        guard canSkip else { return }
        isScrubbing = true
        scrubOrigin = currentTime
        lastScrubSeek = nil
        didSeekWhileScrubbing = false
        autoHideTask?.cancel()
    }

    func scrubChanged(to target: Double) {
        guard isScrubbing else { return }
        let clamped = min(max(target, 0), duration)
        currentTime = clamped
        showHUD(.seek(target: clamped, delta: clamped - scrubOrigin))
        guard phase == .ready else { return }
        // 按下时也会收到零位移回调，轻点不应触发 seek。
        guard PlaybackPolicy.scrubCommits(origin: scrubOrigin, target: clamped, didSeek: didSeekWhileScrubbing)
        else { return }
        let now = ContinuousClock.now
        if let lastScrubSeek, now - lastScrubSeek < Self.scrubSeekInterval { return }
        lastScrubSeek = now
        didSeekWhileScrubbing = true
        let generation = loadGeneration
        Task {
            guard generation == loadGeneration else { return }
            await engine.seek(to: clamped)
        }
    }

    func scrubEnded(commit: Bool) {
        guard isScrubbing else { return }
        isScrubbing = false
        if commit {
            if PlaybackPolicy.scrubCommits(origin: scrubOrigin, target: currentTime, didSeek: didSeekWhileScrubbing) {
                commitSeek(to: currentTime)
            }
        } else {
            currentTime = scrubOrigin
            if let target = PlaybackPolicy.scrubCancelSeek(origin: scrubOrigin, didSeek: didSeekWhileScrubbing) {
                seekExactly(to: target)
            }
        }
        // 控件显示时，松手后中间的按钮立即恢复，预览图不能再停留。
        scheduleHUDClear(after: controlsVisible ? .zero : Self.hudFadeDelay)
        scheduleAutoHide()
    }

    // MARK: 长按

    func speedBoostBegan() {
        guard phase == .ready, isPlaying, !isLocked, !isSpeedBoosted, playbackRate < Self.boostRate else { return }
        engine.setRate(Self.boostRate)
        isSpeedBoosted = true
        showHUD(.speed)
        AccessibilityNotification.Announcement(String(localized: "Playing at 2× speed")).post()
    }

    func speedBoostEnded() {
        guard isSpeedBoosted else { return }
        engine.setRate(playbackRate)
        isSpeedBoosted = false
        // 松手即恢复原速，提示停留会让人以为还在倍速。
        if hud == .speed {
            hudTask?.cancel()
            hud = nil
        }
    }

    // MARK: 音量与亮度 HUD

    func showVolumeHUD(_ level: Double) {
        guard !isLocked else { return }
        showHUD(.volume(min(max(level, 0), 1)))
    }

    func showBrightnessHUD(_ level: Double) {
        guard !isLocked else { return }
        showHUD(.brightness(min(max(level, 0), 1)))
    }

    func levelGestureEnded() {
        scheduleHUDClear(after: Self.hudFadeDelay)
    }

    func boundaryReached() {
        boundaryBumps += 1
    }

    func systemVolumeChanged(to level: Double) {
        // 拖动进度条不经过手势层。音量提示一旦盖住预览，手指不动就不会恢复。
        guard !isScrubbing else { return }
        showHUD(.volume(min(max(level, 0), 1)), clearAfter: Self.volumeKeyHUDDelay)
    }

    // MARK: 缩放

    /// `anchor` 是两指中心，相对容器中心。
    func pinchChanged(scale: CGFloat, anchor: CGPoint) {
        // 画中画根据画面尺寸确定窗口大小，启动和播放期间都要保持 fit。
        guard !isLocked, !pictureInPicture.isActive else { return }
        let fill = fillScale(in: containerSize)
        if pinchStart == nil {
            pinchSnap = PinchSnap(
                startingIn: pictureMode(of: ZoomPolicy.snapped(zoomScale, fillScale: fill), in: containerSize))
        }
        let start = pinchStart ?? (zoomScale, zoomOffset, anchor)
        pinchStart = start
        zoomScale = ZoomPolicy.clamped(start.scale * scale, fillScale: fill)
        zoomOffset = clampedOffset(
            ZoomPolicy.anchoredOffset(
                from: start.offset, startAnchor: start.anchor, anchor: anchor, ratio: zoomScale / start.scale))
        let mode = pictureMode(of: ZoomPolicy.snapped(zoomScale, fillScale: fill), in: containerSize)
        if pinchSnap.entered(mode) { boundaryBumps += 1 }
        showHUD(.zoom(mode, scale: zoomScale))
    }

    /// 手指重新放下的位置和抬起前不同，要从当前画面重新起算，否则画面会跳到新的中心点。
    func pinchResumed(at anchor: CGPoint) {
        guard pinchStart != nil else { return }
        pinchStart = (zoomScale, zoomOffset, anchor)
    }

    func pinchEnded() {
        let wasPinching = pinchStart != nil
        pinchStart = nil
        zoomScale = ZoomPolicy.snapped(zoomScale, fillScale: fillScale(in: containerSize))
        zoomOffset = clampedOffset(zoomOffset)
        if wasPinching { showZoomHUD() }
    }

    func resetZoom() {
        pinchStart = nil
        zoomScale = ZoomPolicy.fitScale
        zoomOffset = .zero
    }

    func restoreDefaultPictureMode() {
        guard !isLocked, !pictureInPicture.isActive else { return }
        pinchStart = nil
        animateZoom(to: ZoomPolicy.fitScale)
        showZoomHUD()
    }

    func setPictureMode(_ mode: PictureMode) {
        guard !pictureInPicture.isActive else { return }
        switch mode {
        case .fit: animateZoom(to: ZoomPolicy.fitScale)
        case .fill: animateZoom(to: fillScale(in: containerSize))
        case .custom: break
        }
        restartAutoHideIfVisible()
    }

    /// 按钮和双指双击是一次性切换，过渡能让人看清画面是放大还是缩小。捏合时画面跟手，不加动画。
    private func animateZoom(to scale: CGFloat) {
        withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .smooth(duration: 0.35)) {
            zoomScale = scale
            zoomOffset = .zero
        }
    }

    func containerResized(from old: CGSize, to new: CGSize) {
        containerSize = new
        guard old != new, pinchStart == nil else { return }
        if pictureMode(of: zoomScale, in: old) == .fill { zoomScale = fillScale(in: new) }
        zoomOffset = clampedOffset(zoomOffset)
    }

    private func clampedOffset(_ offset: CGSize) -> CGSize {
        ZoomPolicy.clampedOffset(offset, scale: zoomScale, videoAspect: videoAspect, container: containerSize)
    }

    // MARK: 界面控件

    func handleSingleTap() {
        if isLocked {
            showUnlockHint()
        } else if controlsVisible {
            hideControls()
        } else {
            showControls()
        }
    }

    func showControls() {
        guard !isLocked else {
            if UIAccessibility.isVoiceOverRunning { showUnlockHint() }
            return
        }
        controlsVisible = true
        scheduleAutoHide()
    }

    func controlsInteracted() {
        restartAutoHideIfVisible()
    }

    /// 屏幕上的画面经过缩放和字幕叠加，所以向引擎要正在显示的这一帧，保留原始分辨率。
    func saveSnapshot() {
        guard phase == .ready, !isSavingSnapshot else { return }
        restartAutoHideIfVisible()
        isSavingSnapshot = true
        snapshotTask = Task {
            defer { isSavingSnapshot = false }
            var image = await engine.captureDisplayedFrame()?.image
            if let captured = image {
                let degrees = VideoRotation.captureDegrees(
                    videoRotation, imageWidth: captured.width, imageHeight: captured.height,
                    sourceWidth: sourceSize.width, sourceHeight: sourceSize.height)
                image = (try? await OffMain.run { VideoRotation.upright(captured, degrees: degrees) }) ?? captured
            }
            let saved = if let image { await PhotoLibrarySaver.save(image) } else { false }
            if image == nil { log.error("snapshot failed at \(self.currentTime, privacy: .public)s") }
            // 播放页已关闭时照片照常保存，只是不再提示。
            guard !Task.isCancelled else { return }
            showHUD(.snapshot(saved ? image : nil), clearAfter: Self.snapshotHUDDuration)
            AccessibilityNotification.Announcement(
                saved ? String(localized: "Saved to Photos") : String(localized: "Couldn't Save Screenshot")
            ).post()
        }
    }

    func voiceOverEnded() {
        if isLocked {
            if unlockHintVisible { showUnlockHint() }
        } else {
            restartAutoHideIfVisible()
        }
    }

    func lock() {
        speedBoostEnded()
        if isScrubbing { scrubEnded(commit: false) }
        presentedPanel = nil
        isLocked = true
        hideControls()
        if UIAccessibility.isVoiceOverRunning { showUnlockHint() }
    }

    func unlock() {
        isLocked = false
        unlockHintVisible = false
        unlockHintTask?.cancel()
        showControls()
    }

    private func showUnlockHint() {
        unlockHintVisible = true
        unlockHintTask?.cancel()
        // VoiceOver 用户需要时间轻扫到解锁按钮。
        guard !UIAccessibility.isVoiceOverRunning else { return }
        unlockHintTask = after(Self.unlockHintDuration) { [weak self] in self?.unlockHintVisible = false }
    }

    // MARK: 加载

    private func load(from startPosition: Double, holdingTimeline: Bool = false) async {
        loadGeneration += 1
        let generation = loadGeneration
        endLeafSessions()
        // 先切换阶段，避免把 `stop()` 发布的零值当作播放进度。
        phase = .loading
        holdsTimeline = holdingTimeline
        isPlaying = false
        // 手势中断时可能没有结束回调。若不重置拖动状态，新视频会忽略时钟更新。
        isScrubbing = false
        pinchStart = nil
        if !holdingTimeline { hud = nil }
        landingTarget = nil
        speedBoostEnded()
        engine.stop()
        NowPlayingMetadata.stage(for: file, on: engine)

        var options = LoadOptions()
        options.preferredAudioLanguages = PlayerSettings.preferredAudioLanguages()
        do {
            try subtitles.prepareLoad(for: file, options: &options)
        } catch {
            log.error("subtitle preparation failed: \(error, privacy: .public)")
        }

        async let rotation = VideoRotation.read(file.url)

        do {
            try await engine.load(
                url: file.url, startPosition: startPosition > 0 ? startPosition : nil, options: options,
                audioSourceStreamIndex: chosenAudioTrackID.map { Int32($0) })
            guard generation == loadGeneration, phase == .loading else { return }
            var pendingTarget: Double?
            if holdsTimeline {
                // 重载期间忽略了时长更新，需要重新读取。
                holdsTimeline = false
                duration = engine.duration
                if currentTime != startPosition { pendingTarget = currentTime }
            }
            // `stop()` 会清掉引擎记住的倍速，重播和重试要沿用用户选的值。
            engine.setRate(playbackRate)
            engine.play()
            phase = .ready
            if let pendingTarget { seekExactly(to: pendingTarget) }
            scheduleAutoHide()
            readVideoDescription()
            if let record { subtitles.sessionDidLoad(file: file, record: record, store: store) }
            pictureInPicture.sessionDidLoad()
            leafSessionActive = true
            let degrees = await rotation
            guard generation == loadGeneration else { return }
            videoRotation = degrees
        } catch is CancellationError {
            log.debug("load cancelled for \(self.file.url.lastPathComponent, privacy: .public)")
        } catch {
            guard generation == loadGeneration else { return }
            fail("load: \(engine.errorInfo?.message ?? String(describing: error))")
        }
    }

    private func endLeafSessions() {
        guard leafSessionActive else { return }
        leafSessionActive = false
        subtitles.sessionWillEnd()
        pictureInPicture.sessionWillEnd()
    }

    private func readVideoDescription() {
        let width = Int(engine.sourceVideoWidth)
        let height = Int(engine.sourceVideoHeight)
        sourceSize = (width, height, engine.sourceVideoPixelAspectRatio)
        mediaInfo = MediaInfoFormatter.videoRows(
            containerFormat: engine.sourceContainerFormat,
            fileExtension: file.url.pathExtension,
            codecName: engine.sourceVideoCodecName,
            width: width,
            height: height,
            videoFormat: engine.sourceVideoFormat,
            frameRate: engine.sourceVideoFrameRate,
            bitrate: engine.sourceVideoBitrate
        )
    }

    /// `load` 抛错和引擎发布的 `.error` 可能来自同一次失败。
    private func fail(_ message: String) {
        if case .failed = phase { return }
        log.error("playback failed: \(message, privacy: .public)")
        phase = .failed(PlaybackPolicy.failure(forFileAt: file.url))
        playbackFailures += 1
        holdsTimeline = false
        isPlaying = false
        speedBoostEnded()
    }

    private func restoreAfterBackgroundTeardown() {
        guard phase == .ready, engine.needsForegroundVideoRestore else { return }
        let generation = loadGeneration
        restoreTask?.cancel()
        restoreTask = Task {
            do {
                // 引擎释放后台视频后要求以暂停状态重建。
                try await engine.reloadAtCurrentPosition { $0.autoplay = false }
            } catch is CancellationError {
                return
            } catch {
                guard generation == loadGeneration else { return }
                fail("foreground restore: \(engine.errorInfo?.message ?? String(describing: error))")
            }
        }
    }

    // MARK: 引擎观察

    /// `@Published` 在 `willSet` 时通知，读取引擎属性会拿到旧值。
    private func subscribe() {
        guard subscriptions.isEmpty else { return }
        engine.$state
            .sink { [weak self] in self?.engineStateChanged($0) }
            .store(in: &subscriptions)
        engine.$playbackPhase
            .sink { [weak self] phase in
                switch phase {
                case .loading, .rebuffering, .stalled: self?.isBuffering = true
                default: self?.isBuffering = false
                }
            }
            .store(in: &subscriptions)
        engine.$duration
            .sink { [weak self] duration in
                guard let self,
                    PlaybackPolicy.acceptsDuration(
                        duration, holdsTimeline: self.holdsTimeline, engineReloading: self.isEngineReloading)
                else { return }
                self.duration = duration
            }
            .store(in: &subscriptions)
        engine.clock.$currentTime
            .removeDuplicates()
            .sink { [weak self] time in
                guard let self,
                    PlaybackPolicy.acceptsClockTick(
                        isScrubbing: self.isScrubbing, engineReloading: self.isEngineReloading,
                        holdsTimeline: self.holdsTimeline, awaitingLanding: self.landingTarget != nil)
                else { return }
                self.currentTime = time
            }
            .store(in: &subscriptions)
        engine.seekEvents
            .sink { [weak self] event in
                guard let self, let target = self.landingTarget, PlaybackPolicy.endsLanding(event, target: target)
                else { return }
                self.landingTarget = nil
                // 暂停时没有后续时钟更新，直接使用引擎报告的落点。
                if case .landed(let rendered) = event.outcome, !self.isScrubbing { self.currentTime = rendered }
            }
            .store(in: &subscriptions)
        // KVO 在任意线程回调，切回主线程之前不能接闭包。
        // 换音轨会换 item，新 item 准备好之前尺寸是零，跳过它，比例才不会闪一下。
        engine.$currentAVPlayerItem
            .map { item -> AnyPublisher<CGSize?, Never> in
                guard let item else { return Just(nil).eraseToAnyPublisher() }
                return item.publisher(for: \.presentationSize)
                    .receive(on: DispatchQueue.main)
                    .filter { $0 != .zero }
                    .map { Optional($0) }
                    .eraseToAnyPublisher()
            }
            .switchToLatest()
            .sink { [weak self] in self?.presentationSize = $0 }
            .store(in: &subscriptions)
        engine.$audioTracks
            .sink { [weak self] in self?.audioTracks = $0 }
            .store(in: &subscriptions)
        engine.$activeAudioTrackIndex
            .sink { [weak self] in self?.activeAudioTrackID = $0 }
            .store(in: &subscriptions)
    }

    private var isEngineReloading: Bool { engineIsLoading && (phase == .ready || phase == .ended) }

    private func engineStateChanged(_ state: PlaybackState) {
        if state != .seeking {
            let wasReloading = isEngineReloading
            engineIsLoading = state == .loading
            // 暂停时重建会话后，时钟不会再主动更新。
            if wasReloading, !engineIsLoading, !isScrubbing { currentTime = engine.currentTime }
        }
        let next = PlaybackPolicy.phase(phase, after: state, failure: PlaybackPolicy.failure(forFileAt: file.url))
        switch state {
        case .playing, .paused:
            // 先切换阶段，自动隐藏要求 `.ready`。
            phase = next
            playingChanged(to: state == .playing)
        case .ended:
            guard next != phase else { return }
            // `willSet` 仍能读到结束前的 `canSeek`。播放结束后它恒为 false。
            seekableAtEnd = engine.canSeek
            phase = next
            isPlaying = false
            speedBoostEnded()
            savePosition(duration)
            autoHideTask?.cancel()
            if !isLocked { controlsVisible = true }
        case .error(let message):
            guard next != phase else { return }
            fail(engine.errorInfo?.message ?? message)
        case .idle, .loading, .seeking:
            break
        }
    }

    private func playingChanged(to playing: Bool) {
        isPlaying = playing
        if playing {
            scheduleAutoHide()
        } else {
            speedBoostEnded()
            autoHideTask?.cancel()
        }
    }

    // MARK: 位置保存

    private func startSaveLoop() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            while true {
                guard (try? await Task.sleep(for: Self.saveInterval)) != nil else { return }
                guard let self else { return }
                if self.isPlaying, self.phase == .ready { self.savePosition(self.currentTime) }
            }
        }
    }

    private func savePosition(_ position: Double) {
        guard let record,
            let saved = PlaybackPolicy.savedPosition(phase: phase, position: position, duration: duration)
        else { return }
        record.position = saved
        record.duration = duration
        record.updatedAt = .now
        store.save()
    }

    // MARK: 计时器

    private func scheduleAutoHide() {
        autoHideTask?.cancel()
        guard foldLayout?.isTabletop != true,
            PlaybackPolicy.autoHides(
                controlsVisible: controlsVisible, isPlaying: isPlaying, isScrubbing: isScrubbing,
                panelOpen: presentedPanel != nil, phase: phase, voiceOverRunning: UIAccessibility.isVoiceOverRunning
            )
        else { return }
        autoHideTask = after(Self.autoHideDelay) { [weak self] in self?.controlsVisible = false }
    }

    private func restartAutoHideIfVisible() {
        if controlsVisible { scheduleAutoHide() }
    }

    private func hideControls() {
        autoHideTask?.cancel()
        controlsVisible = false
    }

    private func showHUD(_ hud: HUD, clearAfter delay: Duration? = nil) {
        hudTask?.cancel()
        self.hud = hud
        if let delay { scheduleHUDClear(after: delay) }
    }

    /// 只在缩放定格后播报，避免捏合过程中连续打断 VoiceOver。
    private func showZoomHUD() {
        showHUD(.zoom(pictureMode, scale: zoomScale), clearAfter: Self.hudFadeDelay)
        AccessibilityNotification.Announcement(HUDFormat.zoomLabel(pictureMode, scale: zoomScale)).post()
    }

    private func scheduleHUDClear(after delay: Duration) {
        hudTask?.cancel()
        hudTask = after(delay) { [weak self] in
            guard let self else { return }
            self.hud = self.isSpeedBoosted ? .speed : nil
        }
    }

    private func commitSeek(to target: Double) {
        currentTime = target
        switch PlaybackPolicy.seekAction(
            phase: phase, reloadingAfterEnd: holdsTimeline, target: target, duration: duration)
        {
        case .seek: seekExactly(to: target)
        case .reload:
            let generation = loadGeneration
            Task {
                guard generation == loadGeneration else { return }
                await load(from: target, holdingTimeline: true)
            }
        case .deferUntilLoaded, .ignore: break
        }
    }

    private func seekExactly(to target: Double) {
        landingTarget = target
        let generation = loadGeneration
        Task {
            guard generation == loadGeneration else { return }
            await engine.seek(to: target, exact: true)
            // 引擎延后或截断 seek 时，可能不会发出匹配的结束事件。
            if landingTarget == target { landingTarget = nil }
        }
    }

    private func fillScale(in container: CGSize) -> CGFloat {
        ZoomPolicy.fillScale(videoAspect: videoAspect, container: container)
    }

    private func after(_ delay: Duration, perform action: @escaping @MainActor () -> Void) -> Task<Void, Never> {
        Task {
            guard (try? await Task.sleep(for: delay)) != nil else { return }
            action()
        }
    }
}
