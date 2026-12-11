import AetherEngine
import Combine
import OSLog
import SwiftUI

/// 一个播放页的引擎与界面状态。全 app 共用一个引擎，每个页面一个 model。
///
/// `init` 不能有副作用。SwiftUI 可能构建并丢弃多个 model，`@State` 只保留第一个，
/// 所以订阅、record 读取和计时器都放在 `start()` 里启动。
@Observable @MainActor
final class PlayerModel {
    enum Phase: Equatable { case idle, loading, ready, ended, failed(Failure) }
    /// 失败页只区分这两种；引擎的报错细节只进日志。
    enum Failure: Equatable { case fileMissing, unplayable }
    enum Panel: String, Identifiable { case subtitles, audio; var id: String { rawValue } }
    enum SkipDirection { case backward, forward }
    enum HUD: Equatable {
        case speed  // 固定 2x
        case volume(Double)  // 0...1
        case brightness(Double)  // 0...1
        case skip(direction: SkipDirection, totalSeconds: Int)
        case seek(target: Double, delta: Double)  // 秒
        case playPause(isPlaying: Bool)  // 切换后的状态，仅在控件隐藏时显示
        case zoom(PictureMode, scale: CGFloat)  // 捏合中、松手后或两指双击复位后的画面模式
    }
    enum PictureMode { case fit, fill, custom }

    let engine: AetherEngine
    let file: VideoFile
    let subtitles: SubtitleModel
    let pictureInPicture: PictureInPictureController

    private(set) var phase: Phase = .idle
    /// 所有停止播放的路径（暂停、结束、失败、加载、关闭）都会把它置为 false，屏幕才能重新休眠。
    private(set) var isPlaying = false {
        didSet { UIApplication.shared.isIdleTimerDisabled = isPlaying }
    }
    private(set) var isBuffering = false
    /// 还在加载或缓冲，画面上要有转圈提示。
    var isWaiting: Bool { phase == .idle || phase == .loading || isBuffering }
    /// 中间一排播放按钮正显示着；这时转圈画在播放按钮里，不在它上面再叠一个。
    var transportShown: Bool { controlsVisible && !isLocked && !isScrubbing }
    private(set) var duration: Double = 0
    private(set) var currentTime: Double = 0
    private(set) var videoAspect: CGFloat?
    private(set) var mediaInfo: [MediaInfoRow] = []
    private(set) var audioTracks: [TrackInfo] = []
    private(set) var activeAudioTrackID: Int?
    private(set) var isScrubbing = false
    private(set) var isSpeedBoosted = false
    /// 进度能拖动或跳转。结束后引擎不接受 seek，改用结束那一刻记下的结果，落点早于结尾时重新加载。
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
    /// 手势拖到头（进度两端、亮度或音量的 0% 和 100%）或捏合吸附到位时加一，只用来触发轻触感。
    private(set) var boundaryBumps = 0
    /// 每次进入失败页加一，只用来触发失败触感。不直接用 `phase` 触发，因为
    /// 重试立刻又失败时，`phase` 在同一轮更新里从失败回到失败，看不出变化。
    private(set) var playbackFailures = 0
    private(set) var zoomScale: CGFloat = 1
    /// 底部控件区（文件名行 + 进度条行）的实测高度，由 PlayerControlsLayer 上报，字幕按它上移避让。
    var bottomControlsHeight: CGFloat = 0

    @ObservationIgnored private let store: PlaybackStore
    @ObservationIgnored private var record: PlaybackRecord?
    @ObservationIgnored private var subscriptions = Set<AnyCancellable>()
    /// 每次开始加载和关闭时递增，迟到的加载就不会改动新会话。
    @ObservationIgnored private var loadGeneration = 0
    @ObservationIgnored private var autoHideTask: Task<Void, Never>?
    @ObservationIgnored private var hudTask: Task<Void, Never>?
    @ObservationIgnored private var unlockHintTask: Task<Void, Never>?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var restoreTask: Task<Void, Never>?
    @ObservationIgnored private var scrubOrigin: Double = 0
    @ObservationIgnored private var lastScrubSeek: ContinuousClock.Instant?
    @ObservationIgnored private var didSeekWhileScrubbing = false
    @ObservationIgnored private var pinchStartScale: CGFloat?
    @ObservationIgnored private var pinchSnap = PinchSnap(startingIn: .fit)
    /// 首次加载时按宽高比定下，两指双击复位回到它。
    @ObservationIgnored private var defaultPictureMode: PictureMode = .fit
    /// 默认填充只在横屏应用，竖屏时（含播放中转回竖屏）挂起等下一次横屏，因为竖屏里铺满宽银幕要放大约 5 倍。
    @ObservationIgnored private var defaultFillPending = false
    @ObservationIgnored private var leafSessionActive = false
    /// 最近一次精确 seek 的目标，直到引擎报告它结束；在那之前的时钟 tick 带的还是旧位置
    /// （时钟要等 seek 的头几个 await 过后才切成乐观值）。
    @ObservationIgnored private var landingTarget: Double?
    /// 画面布局所用的全屏尺寸，fit 和 fill 都以它为基准。
    private var containerSize: CGSize = .zero
    /// 引擎自己报告 `.loading` 时为 true，包括它内部的重载（切音轨、回前台恢复），
    /// 这期间引擎的时钟和 duration 读数为 0。
    @ObservationIgnored private var engineIsLoading = false
    /// 结束前能否 seek；结束后引擎的 `canSeek` 恒为 false。
    @ObservationIgnored private var seekableAtEnd = false
    /// 结束后从某处重新加载期间为 true，进度条停在落点，不显示 `stop()` 发布的 0。
    @ObservationIgnored private var holdsTimeline = false
    /// 用户在音轨面板选的音轨（本地文件上 `TrackInfo.id` 就是容器的 stream index）。
    /// `stop()` 会清掉引擎的当前音轨，重播、结束后跳转、重试重新加载时靠它沿用；没选过时交给语言偏好。
    @ObservationIgnored private var chosenAudioTrackID: Int?

    private let log = Logger(subsystem: "dev.moov.app", category: "Player")

    /// shortcut: 0.15 s 是按引擎文档估的，真机上实测每秒能完成多少次 seek 后再调。
    private static let scrubSeekInterval: Duration = .milliseconds(150)
    private static let autoHideDelay: Duration = .seconds(3)
    private static let hudFadeDelay: Duration = .milliseconds(500)
    private static let skipHUDDelay: Duration = .milliseconds(600)
    private static let volumeKeyHUDDelay: Duration = .seconds(1)
    private static let unlockHintDuration: Duration = .seconds(3)
    private static let saveInterval: Duration = .seconds(5)

    init(engine: AetherEngine, file: VideoFile, store: PlaybackStore) {
        self.engine = engine
        self.file = file
        self.store = store
        subtitles = SubtitleModel(engine: engine)
        pictureInPicture = PictureInPictureController(engine: engine)
        pictureInPicture.onWillStart = { [weak self] in self?.resetZoom() }
    }

    var pictureMode: PictureMode { pictureMode(of: zoomScale, in: containerSize) }

    /// 拖动进度会被接受的状态。横滑和进度条共用；某个方向的 skip 看 `acceptsSkip`。
    var canSkip: Bool { canSeek && !isLocked }

    /// 这个方向的 `skip` 会真正跳转。结束后往后跳没有去处；结束后重新加载期间仍接受，连续双击才能累加。
    func acceptsSkip(_ direction: SkipDirection) -> Bool {
        !isLocked
            && PlaybackPolicy.acceptsSkip(direction, phase: phase, canSeek: canSeek, reloadingAfterEnd: holdsTimeline)
    }

    private func pictureMode(of scale: CGFloat, in container: CGSize) -> PictureMode {
        if ZoomPolicy.isClose(scale, to: 1) { return .fit }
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
        for task in [autoHideTask, hudTask, unlockHintTask, saveTask, restoreTask] { task?.cancel() }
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
            pictureInPicture.sceneDidBecomeActive()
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
            // 引擎在 seek 途中会忽略切换；这时闪 HUD 会显示一个没发生的变化。
            guard engine.state != .seeking else { return }
            if !controlsVisible {
                showHUD(.playPause(isPlaying: !isPlaying), clearAfter: Self.hudFadeDelay)
                AccessibilityNotification.Announcement(
                    isPlaying ? String(localized: "Pause") : String(localized: "Play")
                ).post()
            }
            engine.togglePlayPause()
        case .idle, .loading, .failed:
            break
        }
    }

    /// `accumulatedTotal` 只用于 HUD 显示；每次调用都从 `currentTime` 起步进 `seconds`，
    /// 上一次 skip 的 seek 还在进行时，`currentTime` 已经是它的目标位置。
    func skip(_ direction: SkipDirection, seconds: Int, accumulatedTotal: Int) {
        guard acceptsSkip(direction) else { return }
        restartAutoHideIfVisible()
        let delta = Double(direction == .forward ? seconds : -seconds)
        commitSeek(to: PlaybackPolicy.skipTarget(from: currentTime, by: delta, duration: duration))
        showHUD(.skip(direction: direction, totalSeconds: accumulatedTotal), clearAfter: Self.skipHUDDelay)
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
        // 结束后引擎不接受 seek，松手时再按落点重新加载。
        guard phase == .ready else { return }
        let now = ContinuousClock.now
        if let lastScrubSeek, now - lastScrubSeek < Self.scrubSeekInterval { return }
        lastScrubSeek = now
        didSeekWhileScrubbing = true
        Task { await engine.seek(to: clamped) }
    }

    func scrubEnded(commit: Bool) {
        guard isScrubbing else { return }
        isScrubbing = false
        if commit {
            // 轻点进度条也会成对收到开始和结束，没移动过不提交。结束后提交会从片尾重新加载、被引擎倒回 0，
            // 播放中提交会精确 seek 回按下时的位置。
            if PlaybackPolicy.scrubCommits(origin: scrubOrigin, target: currentTime, didSeek: didSeekWhileScrubbing) {
                commitSeek(to: currentTime)
            }
        } else {
            currentTime = scrubOrigin
            // 节流的拖动 seek 已经移动了播放位置，取消时必须 seek 回去。
            if let target = PlaybackPolicy.scrubCancelSeek(origin: scrubOrigin, didSeek: didSeekWhileScrubbing) {
                seekExactly(to: target)
            }
        }
        scheduleHUDClear(after: Self.hudFadeDelay)
        scheduleAutoHide()
    }

    // MARK: 长按

    func speedBoostBegan() {
        guard phase == .ready, isPlaying, !isLocked, !isSpeedBoosted else { return }
        engine.setRate(2)
        isSpeedBoosted = true
        showHUD(.speed)
        AccessibilityNotification.Announcement(String(localized: "Playing at 2× speed")).post()
    }

    func speedBoostEnded() {
        guard isSpeedBoosted else { return }
        engine.setRate(1)
        isSpeedBoosted = false
        if hud == .speed { scheduleHUDClear(after: Self.hudFadeDelay) }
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

    /// 手势拖到了范围的一端。
    func boundaryReached() {
        boundaryBumps += 1
    }

    /// 物理音量键改了系统音量。窗口里的 MPVolumeView 压住了系统音量 HUD，由这里代替；
    /// 锁定时也显示，连续按键时计时重新开始。
    func systemVolumeChanged(to level: Double) {
        showHUD(.volume(min(max(level, 0), 1)), clearAfter: Self.volumeKeyHUDDelay)
    }

    // MARK: 缩放

    func pinchChanged(scale: CGFloat) {
        // 画中画按画面确定窗口大小，运行期间画面必须保持 fit。
        guard !isLocked, !pictureInPicture.isActive else { return }
        let fill = fillScale(in: containerSize)
        if pinchStartScale == nil {
            pinchSnap = PinchSnap(
                startingIn: pictureMode(of: ZoomPolicy.snapped(zoomScale, fillScale: fill), in: containerSize))
        }
        let start = pinchStartScale ?? zoomScale
        pinchStartScale = start
        defaultFillPending = false
        zoomScale = ZoomPolicy.clamped(start * scale, fillScale: fill)
        // 按松手后会吸附到的模式显示，捏进吸附范围就能看到「适应」或「填充」；松手后再淡出。
        let mode = pictureMode(of: ZoomPolicy.snapped(zoomScale, fillScale: fill), in: containerSize)
        if pinchSnap.entered(mode) { boundaryBumps += 1 }
        showHUD(.zoom(mode, scale: zoomScale))
    }

    func pinchEnded() {
        // pinchChanged 被拒绝（画中画运行中）时没有缩放发生，不显示浮层。
        let wasPinching = pinchStartScale != nil
        pinchStartScale = nil
        zoomScale = ZoomPolicy.snapped(zoomScale, fillScale: fillScale(in: containerSize))
        if wasPinching { showZoomHUD() }
    }

    /// 画中画启动前调用，画中画要求画面保持 fit。
    func resetZoom() {
        pinchStartScale = nil
        defaultFillPending = false
        zoomScale = 1
    }

    /// 两指双击时回到首次加载时按宽高比定下的默认模式。
    func restoreDefaultPictureMode() {
        guard !isLocked, !pictureInPicture.isActive else { return }
        pinchStartScale = nil
        zoomScale = 1
        defaultFillPending = defaultPictureMode == .fill
        applyPendingDefaultFill()
        showZoomHUD()
    }

    func setPictureMode(_ mode: PictureMode) {
        // 画中画按画面确定窗口大小，运行期间画面必须保持 fit。
        guard !pictureInPicture.isActive else { return }
        defaultFillPending = false
        switch mode {
        case .fit: zoomScale = 1
        case .fill: zoomScale = fillScale(in: containerSize)
        case .custom: break
        }
        restartAutoHideIfVisible()
    }

    /// 旋转后让 "fill" 继续铺满；fit 和自由缩放比例保持不变。
    /// 默认填充的片子转到竖屏时回到 fit，转回横屏再铺满，不区分 fill 是默认套用的还是用户选的。
    func containerResized(from old: CGSize, to new: CGSize) {
        containerSize = new
        if defaultFillPending {
            applyPendingDefaultFill()
            return
        }
        guard old != new, pictureMode(of: zoomScale, in: old) == .fill, pinchStartScale == nil else { return }
        if defaultPictureMode == .fill {
            zoomScale = 1
            defaultFillPending = true
            applyPendingDefaultFill()
        } else {
            zoomScale = fillScale(in: new)
        }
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

    /// 锁定时不显示控件；这时 VoiceOver 开着（含锁定期间才打开）就改为给出常驻的解锁按钮。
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

    /// VoiceOver 下控件和解锁按钮都不自动隐藏，关掉后要补上各自的计时。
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
        // 和 autoHides 一样，VoiceOver 下不自动隐藏，因为读屏用户要先轻扫找到按钮，3 秒常常不够。
        guard !UIAccessibility.isVoiceOverRunning else { return }
        unlockHintTask = after(Self.unlockHintDuration) { [weak self] in self?.unlockHintVisible = false }
    }

    // MARK: 加载

    private func load(from startPosition: Double, holdingTimeline: Bool = false) async {
        loadGeneration += 1
        let generation = loadGeneration
        endLeafSessions()
        // 必须在 stop() 之前，否则 stop() 发布的 0 会被当成进度显示或保存。
        phase = .loading
        holdsTimeline = holdingTimeline
        isPlaying = false
        // 手势被打断、没收到对应的 ...Ended 调用时，新会话不能因此一直忽略时钟。
        isScrubbing = false
        pinchStartScale = nil
        // 结束后跳转触发的重新加载要留着刚显示的跳转浮层，它按自己的计时淡出。
        if !holdingTimeline { hud = nil }
        landingTarget = nil
        speedBoostEnded()
        engine.stop()
        // stop() 会清掉 Now Playing 信息，所以要在它之后再布置。
        NowPlayingMetadata.stage(for: file, on: engine)

        var options = LoadOptions()
        options.preferredAudioLanguages = PlayerSettings.preferredAudioLanguages()
        options.preferredDecodePath = PlayerSettings.decodePath()
        do {
            try subtitles.prepareLoad(for: file, options: &options)
        } catch {
            // 外挂字幕发现失败不能阻塞视频；字幕面板会显示已加载的内容。
            log.error("subtitle preparation failed: \(error, privacy: .public)")
        }

        do {
            try await engine.load(
                url: file.url, startPosition: startPosition > 0 ? startPosition : nil, options: options,
                audioSourceStreamIndex: chosenAudioTrackID.map { Int32($0) })
            // 加载期间引擎已报告失败（fail 置了 .failed）时不再开播，也不建立叶子会话。
            guard generation == loadGeneration, phase == .loading else { return }
            // 重新加载期间又跳转过（连续双击），currentTime 是最后的落点，补一次 seek。
            var pendingTarget: Double?
            if holdsTimeline {
                // 加载期间 duration 的发布被挡掉了，这里补读一次；没有补 seek 时位置交给接下来的时钟 tick。
                holdsTimeline = false
                duration = engine.duration
                if currentTime != startPosition { pendingTarget = currentTime }
            }
            engine.play()
            phase = .ready
            if let pendingTarget { seekExactly(to: pendingTarget) }
            scheduleAutoHide()
            // 重播、重试也走这里；默认模式只在首次拿到宽高比时定一次，不覆盖用户之后的选择。
            let isFirstDescription = videoAspect == nil
            readVideoDescription()
            if isFirstDescription, videoAspect != nil { adoptDefaultPictureMode() }
            if let record { subtitles.sessionDidLoad(file: file, record: record, store: store) }
            pictureInPicture.sessionDidLoad()
            leafSessionActive = true
        } catch is CancellationError {
            log.debug("load cancelled for \(self.file.url.lastPathComponent, privacy: .public)")
        } catch {
            guard generation == loadGeneration else { return }
            fail("load: \(engine.errorInfo?.message ?? String(describing: error))")
        }
    }

    /// 保证每个 `sessionDidLoad` 恰好配一个 `sessionWillEnd`。
    private func endLeafSessions() {
        guard leafSessionActive else { return }
        leafSessionActive = false
        subtitles.sessionWillEnd()
        pictureInPicture.sessionWillEnd()
    }

    private func readVideoDescription() {
        let width = Int(engine.sourceVideoWidth)
        let height = Int(engine.sourceVideoHeight)
        let displayWidth = Double(width) * engine.sourceVideoPixelAspectRatio
        videoAspect = width > 0 && height > 0 ? CGFloat(displayWidth / Double(height)) : nil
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

    private func adoptDefaultPictureMode() {
        defaultPictureMode = ZoomPolicy.defaultsToFill(videoAspect: videoAspect) ? .fill : .fit
        defaultFillPending = defaultPictureMode == .fill
        applyPendingDefaultFill()
    }

    private func applyPendingDefaultFill() {
        guard defaultFillPending, pinchStartScale == nil, !pictureInPicture.isActive,
            let scale = ZoomPolicy.defaultFillScale(videoAspect: videoAspect, container: containerSize)
        else { return }
        defaultFillPending = false
        zoomScale = scale
    }

    /// 同一次失败既会让 `load` 抛错，又会让 `$state` 发布 `.error`，只报告并记录一次。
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
        // 引擎会释放没有理由保留的后台视频（暂停超过宽限期，或关闭后台音频时仍在播放），宿主必须重建。
        guard phase == .ready, engine.needsForegroundVideoRestore else { return }
        let generation = loadGeneration
        restoreTask?.cancel()
        restoreTask = Task {
            do {
                // 引擎把已释放的会话报告为暂停，并要求以暂停状态重建；只有这次重建会读取 mount 的 autoplay 标志。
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

    /// `@Published` 在 willSet 时触发，每个 sink 都用收到的值，不读引擎属性。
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
                // 暂停的会话不走时钟，所以直接取落点位置。
                if case .landed(let rendered) = event.outcome, !self.isScrubbing { self.currentTime = rendered }
            }
            .store(in: &subscriptions)
        engine.$audioTracks
            .sink { [weak self] in self?.audioTracks = $0 }
            .store(in: &subscriptions)
        engine.$activeAudioTrackIndex
            .sink { [weak self] in self?.activeAudioTrackID = $0 }
            .store(in: &subscriptions)
    }

    /// 引擎内部重建一个已经播放过的会话，这时读到的 0 不是真实位置。
    private var isEngineReloading: Bool { engineIsLoading && phase == .ready }

    private func engineStateChanged(_ state: PlaybackState) {
        if state != .seeking {
            let wasReloading = isEngineReloading
            engineIsLoading = state == .loading
            // 重建期间被跳过的时钟 tick 可能不会再来（暂停的会话不走时钟）。
            if wasReloading, !engineIsLoading, !isScrubbing { currentTime = engine.currentTime }
        }
        switch state {
        case .playing:
            isPlaying = true
            scheduleAutoHide()
        case .paused:
            isPlaying = false
            speedBoostEnded()
            autoHideTask?.cancel()
        case .ended:
            guard phase == .ready else { return }
            // sink 在 willSet 时触发，这时 engine.state 还是结束前的状态，canSeek 读到的是结束前能否 seek。
            seekableAtEnd = engine.canSeek
            phase = .ended
            isPlaying = false
            speedBoostEnded()
            savePosition(duration)
            // 重播按钮在控件里，所以结束时控件保持显示（锁定时则在解锁后显示）。
            autoHideTask?.cancel()
            if !isLocked { controlsVisible = true }
        case .error(let message):
            guard phase == .loading || phase == .ready else { return }
            fail(engine.errorInfo?.message ?? message)
        case .idle, .loading, .seeking:
            // ready 之后的 .loading 是切音轨或重载，不是重新打开；.seeking 是瞬态。
            break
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
        guard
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

    /// VoiceOver 播报和发起 HUD 的动作放在一起，只播报每次手势出现一次的 HUD（加速、播放暂停、缩放）；
    /// 音量、亮度和 seek 连续变化，不播报。捏合中浮层数值连续变化，缩放只在这里（松手或两指双击后）播报一次。
    private func showZoomHUD() {
        showHUD(.zoom(pictureMode, scale: zoomScale), clearAfter: Self.hudFadeDelay)
        AccessibilityNotification.Announcement(HUDFormat.zoomLabel(pictureMode, scale: zoomScale)).post()
    }

    private func scheduleHUDClear(after delay: Duration) {
        hudTask?.cancel()
        // 加速期间显示的临时 HUD 消失后，把画面还给加速提示。
        hudTask = after(delay) { [weak self] in
            guard let self else { return }
            self.hud = self.isSpeedBoosted ? .speed : nil
        }
    }

    /// 提交一次跳转。结束后引擎不接受 seek，落点早于结尾就从那里重新加载接着播，否则停在结尾；
    /// 重新加载期间的跳转只更新 `currentTime`（holdsTimeline 挡住了时钟），加载完成后补 seek。
    private func commitSeek(to target: Double) {
        currentTime = target
        switch PlaybackPolicy.seekAction(
            phase: phase, reloadingAfterEnd: holdsTimeline, target: target, duration: duration)
        {
        case .seek: seekExactly(to: target)
        case .reload: Task { await load(from: target, holdingTimeline: true) }
        case .deferUntilLoaded, .ignore: break
        }
    }

    private func seekExactly(to target: Double) {
        landingTarget = target
        Task {
            await engine.seek(to: target, exact: true)
            // 没有收到匹配的事件（seek 被延后或被截断）时兜底，时钟这时已经在目标位置。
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
