import AetherEngine
import Foundation
import Testing

@testable import Moov

struct PlaybackPolicyTests {
    @Test func endedIsSavedAsTheEnd() {
        // 引擎时钟停在结尾前，记成结尾，下次 ResumePolicy 才会从头播放。
        #expect(PlaybackPolicy.savedPosition(phase: .ended, position: 590, duration: 600) == 600)
    }

    @Test func readyPositionIsClampedToTheTimeline() {
        #expect(PlaybackPolicy.savedPosition(phase: .ready, position: 42, duration: 600) == 42)
        #expect(PlaybackPolicy.savedPosition(phase: .ready, position: -1, duration: 600) == 0)
        #expect(PlaybackPolicy.savedPosition(phase: .ready, position: 700, duration: 600) == 600)
    }

    @Test func unreliableReadingsAreNotSaved() {
        for phase: PlayerModel.Phase in [.idle, .loading, .failed(.unplayable), .failed(.fileMissing)] {
            #expect(PlaybackPolicy.savedPosition(phase: phase, position: 42, duration: 600) == nil)
        }
        #expect(PlaybackPolicy.savedPosition(phase: .ready, position: 42, duration: 0) == nil)
        #expect(PlaybackPolicy.savedPosition(phase: .ready, position: .nan, duration: 600) == nil)
    }

    @Test func skipStaysInsideTheVideo() {
        #expect(PlaybackPolicy.skipTarget(from: 100, by: 10, duration: 600) == 110)
        #expect(PlaybackPolicy.skipTarget(from: 5, by: -10, duration: 600) == 0)
        #expect(PlaybackPolicy.skipTarget(from: 595, by: 10, duration: 600) == 600)
    }

    /// 结束后往回跳或拖到结尾之前会重新加载；往后跳到结尾什么都不做。
    @Test func seekingAfterTheEndReloadsOnlyBeforeTheEnd() {
        let back = PlaybackPolicy.skipTarget(from: 600, by: -10, duration: 600)
        #expect(PlaybackPolicy.reloadsAfterEnd(target: back, duration: 600))
        let forward = PlaybackPolicy.skipTarget(from: 595, by: 10, duration: 600)
        #expect(!PlaybackPolicy.reloadsAfterEnd(target: forward, duration: 600))
        #expect(PlaybackPolicy.reloadsAfterEnd(target: 0, duration: 600))
    }

    /// 结束时时钟可能停在结尾前一点，比如 12 s 的片子停在 11.97 s；从那里加载，引擎会当作片尾、播放前倒回 0。
    @Test func targetsHuggingTheEndDoNotReload() {
        #expect(!PlaybackPolicy.reloadsAfterEnd(target: 29.97, duration: 30))
        #expect(!PlaybackPolicy.reloadsAfterEnd(target: 29.4, duration: 30))
        #expect(PlaybackPolicy.reloadsAfterEnd(target: 14, duration: 30))
    }

    @Test func seekActionFollowsThePhase() {
        func action(
            _ phase: PlayerModel.Phase, reloading: Bool = false, target: Double = 14
        ) -> PlaybackPolicy.SeekAction {
            PlaybackPolicy.seekAction(phase: phase, reloadingAfterEnd: reloading, target: target, duration: 30)
        }
        #expect(action(.ready) == .seek)
        #expect(action(.ended) == .reload)
        #expect(action(.ended, target: 30) == .ignore)
        // 结束后重新加载期间又跳转，等加载完成再补 seek，不再重开一次加载。
        #expect(action(.loading, reloading: true) == .deferUntilLoaded)
        #expect(action(.loading) == .ignore)
        #expect(action(.idle) == .ignore)
        #expect(action(.failed(.unplayable)) == .ignore)
    }

    @Test func skipAcceptanceAfterTheEnd() {
        #expect(PlaybackPolicy.acceptsSkip(.forward, phase: .ready, canSeek: true, reloadingAfterEnd: false))
        #expect(PlaybackPolicy.acceptsSkip(.backward, phase: .ended, canSeek: true, reloadingAfterEnd: false))
        #expect(!PlaybackPolicy.acceptsSkip(.forward, phase: .ended, canSeek: true, reloadingAfterEnd: false))
        // 结束前就不能 seek 的片源，结束后也不能。
        #expect(!PlaybackPolicy.acceptsSkip(.backward, phase: .ended, canSeek: false, reloadingAfterEnd: false))
        // 连续双击时，第一下触发的重新加载期间，后面几下照样累加。
        #expect(PlaybackPolicy.acceptsSkip(.backward, phase: .loading, canSeek: false, reloadingAfterEnd: true))
        #expect(!PlaybackPolicy.acceptsSkip(.backward, phase: .loading, canSeek: false, reloadingAfterEnd: false))
        #expect(
            !PlaybackPolicy.acceptsSkip(.backward, phase: .failed(.unplayable), canSeek: true, reloadingAfterEnd: false)
        )
    }

    /// 轻点进度条会成对收到开始和结束，没移动过不算跳转。
    @Test func scrubCommitsOnlyAfterMoving() {
        #expect(!PlaybackPolicy.scrubCommits(origin: 29.97, target: 29.97, didSeek: false))
        #expect(PlaybackPolicy.scrubCommits(origin: 29.97, target: 14, didSeek: false))
        // 拖回原处，但中途节流 seek 已经移动过播放位置，要精确 seek 回来。
        #expect(PlaybackPolicy.scrubCommits(origin: 42, target: 42, didSeek: true))
    }

    @Test func cancelledScrubSeeksBackOnlyAfterASeek() {
        #expect(PlaybackPolicy.scrubCancelSeek(origin: 42, didSeek: true) == 42)
        #expect(PlaybackPolicy.scrubCancelSeek(origin: 42, didSeek: false) == nil)
    }

    @Test func timelineReadingsDuringReloadsAreHeld() {
        #expect(PlaybackPolicy.acceptsDuration(600, holdsTimeline: false, engineReloading: false))
        // 结束后重新加载时，stop() 发布的 0 和加载中的读数都不收，进度条停在落点。
        #expect(!PlaybackPolicy.acceptsDuration(0, holdsTimeline: true, engineReloading: false))
        #expect(!PlaybackPolicy.acceptsDuration(600, holdsTimeline: true, engineReloading: false))
        // 引擎自己重建时只挡 0。
        #expect(!PlaybackPolicy.acceptsDuration(0, holdsTimeline: false, engineReloading: true))
        #expect(PlaybackPolicy.acceptsDuration(600, holdsTimeline: false, engineReloading: true))

        #expect(
            PlaybackPolicy.acceptsClockTick(
                isScrubbing: false, engineReloading: false, holdsTimeline: false, awaitingLanding: false))
        #expect(
            !PlaybackPolicy.acceptsClockTick(
                isScrubbing: false, engineReloading: false, holdsTimeline: true, awaitingLanding: false))
        #expect(
            !PlaybackPolicy.acceptsClockTick(
                isScrubbing: false, engineReloading: false, holdsTimeline: false, awaitingLanding: true))
        #expect(
            !PlaybackPolicy.acceptsClockTick(
                isScrubbing: true, engineReloading: false, holdsTimeline: false, awaitingLanding: false))
        #expect(
            !PlaybackPolicy.acceptsClockTick(
                isScrubbing: false, engineReloading: true, holdsTimeline: false, awaitingLanding: false))
    }

    /// 精确 seek 会顶掉还没完成的节流 seek，那个 `.superseded` 的目标常常就在落点附近，不能当成落点。
    @Test func onlyARealEndOfTheSeekOpensTheLandingGate() {
        func event(_ outcome: SeekEvent.Outcome, target: Double = 100) -> SeekEvent {
            SeekEvent(id: 1, origin: .programmatic, outcome: outcome, target: target)
        }
        #expect(PlaybackPolicy.endsLanding(event(.landed(renderedTime: 99.8)), target: 100))
        #expect(PlaybackPolicy.endsLanding(event(.stalled), target: 100))
        #expect(PlaybackPolicy.endsLanding(event(.rejected(.noActiveSession)), target: 100))
        #expect(!PlaybackPolicy.endsLanding(event(.superseded, target: 99.8), target: 100))
        #expect(!PlaybackPolicy.endsLanding(event(.began), target: 100))
        // 别的 seek 落地。
        #expect(!PlaybackPolicy.endsLanding(event(.landed(renderedTime: 40), target: 40), target: 100))
    }

    /// 文件不在了提示「文件不在」，在的话才是打不开。
    @Test func failureDependsOnWhetherTheFileIsThere() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "PlaybackPolicyTests-\(UUID().uuidString).mkv")
        #expect(PlaybackPolicy.failure(forFileAt: url) == .fileMissing)
        try Data().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(PlaybackPolicy.failure(forFileAt: url) == .unplayable)
    }

    @Test func controlsAutoHideOnlyWhilePlayingUntouched() {
        #expect(autoHides())
        #expect(!autoHides(controlsVisible: false))
        #expect(!autoHides(isPlaying: false))
        #expect(!autoHides(isScrubbing: true))
        #expect(!autoHides(panelOpen: true))
        #expect(!autoHides(phase: .loading))
        #expect(!autoHides(phase: .ended))
    }

    @Test func voiceOverKeepsControlsVisible() {
        #expect(!autoHides(voiceOverRunning: true))
    }

    private func autoHides(
        controlsVisible: Bool = true, isPlaying: Bool = true, isScrubbing: Bool = false, panelOpen: Bool = false,
        phase: PlayerModel.Phase = .ready, voiceOverRunning: Bool = false
    ) -> Bool {
        PlaybackPolicy.autoHides(
            controlsVisible: controlsVisible, isPlaying: isPlaying, isScrubbing: isScrubbing, panelOpen: panelOpen,
            phase: phase, voiceOverRunning: voiceOverRunning)
    }
}
