import AetherEngine
import Foundation
import Testing

@testable import Moov

struct PlaybackPolicyTests {
    @Test func endedIsSavedAsTheEnd() {
        #expect(PlaybackPolicy.savedPosition(phase: .ended, position: 590, duration: 600) == 600)
    }

    @Test func readyPositionIsClampedToTheTimeline() {
        #expect(PlaybackPolicy.savedPosition(phase: .ready, position: 42, duration: 600) == 42)
        #expect(PlaybackPolicy.savedPosition(phase: .ready, position: -1, duration: 600) == 0)
        #expect(PlaybackPolicy.savedPosition(phase: .ready, position: 700, duration: 600) == 600)
    }

    @Test func unreliableReadingsAreNotSaved() {
        for phase: PlayerPhase in [.idle, .loading, .failed(.unplayable), .failed(.fileMissing)] {
            #expect(PlaybackPolicy.savedPosition(phase: phase, position: 42, duration: 600) == nil)
        }
        #expect(PlaybackPolicy.savedPosition(phase: .ready, position: 42, duration: 0) == nil)
        #expect(PlaybackPolicy.savedPosition(phase: .ready, position: .nan, duration: 600) == nil)
    }

    @Test func playingOrPausedAfterTheEndReturnsToReady() {
        #expect(phase(.ended, after: .playing) == .ready)
        #expect(phase(.ended, after: .paused) == .ready)
    }

    @Test func errorsFailOnlyALoadingOrReadyPage() {
        let error = PlaybackState.error("boom")
        #expect(phase(.loading, after: error) == .failed(.unplayable))
        #expect(phase(.ready, after: error) == .failed(.unplayable))
        #expect(phase(.ended, after: error) == .ended)
        #expect(phase(.failed(.fileMissing), after: error) == .failed(.fileMissing))
    }

    @Test func reloadingWhileReadyStaysReady() {
        #expect(phase(phase(.ready, after: .loading), after: .paused) == .ready)
    }

    @Test func onlyAReadyPageEnds() {
        #expect(phase(.ready, after: .ended) == .ended)
        for other: PlayerPhase in [.idle, .loading, .ended, .failed(.unplayable)] {
            #expect(phase(other, after: .ended) == other)
        }
    }

    private func phase(_ phase: PlayerPhase, after state: PlaybackState) -> PlayerPhase {
        PlaybackPolicy.phase(phase, after: state, failure: .unplayable)
    }

    @Test func skipStaysInsideTheVideo() {
        #expect(PlaybackPolicy.skipTarget(from: 100, by: 10, duration: 600) == 110)
        #expect(PlaybackPolicy.skipTarget(from: 5, by: -10, duration: 600) == 0)
        #expect(PlaybackPolicy.skipTarget(from: 595, by: 10, duration: 600) == 600)
    }

    @Test func skippedSecondsStopAtTheEdges() {
        #expect(PlaybackPolicy.skippedSeconds(from: 100, by: -10, duration: 600) == 10)
        #expect(PlaybackPolicy.skippedSeconds(from: 4.2, by: -10, duration: 600) == 4)
        #expect(PlaybackPolicy.skippedSeconds(from: 0, by: -10, duration: 600) == 0)
        #expect(PlaybackPolicy.skippedSeconds(from: 597, by: 10, duration: 600) == 3)
    }

    @Test func seekingAfterTheEndReloadsOnlyBeforeTheEnd() {
        let back = PlaybackPolicy.skipTarget(from: 600, by: -10, duration: 600)
        #expect(PlaybackPolicy.reloadsAfterEnd(target: back, duration: 600))
        let forward = PlaybackPolicy.skipTarget(from: 595, by: 10, duration: 600)
        #expect(!PlaybackPolicy.reloadsAfterEnd(target: forward, duration: 600))
        #expect(PlaybackPolicy.reloadsAfterEnd(target: 0, duration: 600))
    }

    /// 引擎时钟可能停在 11.97 秒。对 12 秒的视频，从这里重载会跳到片头。
    @Test func targetsHuggingTheEndDoNotReload() {
        #expect(!PlaybackPolicy.reloadsAfterEnd(target: 29.97, duration: 30))
        #expect(!PlaybackPolicy.reloadsAfterEnd(target: 29.4, duration: 30))
        #expect(PlaybackPolicy.reloadsAfterEnd(target: 14, duration: 30))
    }

    @Test func seekActionFollowsThePhase() {
        func action(
            _ phase: PlayerPhase, reloading: Bool = false, target: Double = 14
        ) -> PlaybackPolicy.SeekAction {
            PlaybackPolicy.seekAction(phase: phase, reloadingAfterEnd: reloading, target: target, duration: 30)
        }
        #expect(action(.ready) == .seek)
        #expect(action(.ended) == .reload)
        #expect(action(.ended, target: 30) == .ignore)
        #expect(action(.loading, reloading: true) == .deferUntilLoaded)
        #expect(action(.loading) == .ignore)
        #expect(action(.idle) == .ignore)
        #expect(action(.failed(.unplayable)) == .ignore)
    }

    @Test func skipAcceptanceAfterTheEnd() {
        #expect(PlaybackPolicy.acceptsSkip(.forward, phase: .ready, canSeek: true, reloadingAfterEnd: false))
        #expect(PlaybackPolicy.acceptsSkip(.backward, phase: .ended, canSeek: true, reloadingAfterEnd: false))
        #expect(!PlaybackPolicy.acceptsSkip(.forward, phase: .ended, canSeek: true, reloadingAfterEnd: false))
        #expect(!PlaybackPolicy.acceptsSkip(.backward, phase: .ended, canSeek: false, reloadingAfterEnd: false))
        #expect(PlaybackPolicy.acceptsSkip(.backward, phase: .loading, canSeek: false, reloadingAfterEnd: true))
        #expect(!PlaybackPolicy.acceptsSkip(.backward, phase: .loading, canSeek: false, reloadingAfterEnd: false))
        #expect(
            !PlaybackPolicy.acceptsSkip(.backward, phase: .failed(.unplayable), canSeek: true, reloadingAfterEnd: false)
        )
    }

    /// 轻点进度条也会触发拖动开始和结束。
    @Test func scrubCommitsOnlyAfterMoving() {
        #expect(!PlaybackPolicy.scrubCommits(origin: 29.97, target: 29.97, didSeek: false))
        #expect(PlaybackPolicy.scrubCommits(origin: 29.97, target: 14, didSeek: false))
        // 手指回到起点时，拖动期间的 seek 可能已经改变了播放位置。
        #expect(PlaybackPolicy.scrubCommits(origin: 42, target: 42, didSeek: true))
    }

    @Test func cancelledScrubSeeksBackOnlyAfterASeek() {
        #expect(PlaybackPolicy.scrubCancelSeek(origin: 42, didSeek: true) == 42)
        #expect(PlaybackPolicy.scrubCancelSeek(origin: 42, didSeek: false) == nil)
    }

    @Test func timelineReadingsDuringReloadsAreHeld() {
        #expect(PlaybackPolicy.acceptsDuration(600, holdsTimeline: false, engineReloading: false))
        #expect(!PlaybackPolicy.acceptsDuration(0, holdsTimeline: true, engineReloading: false))
        #expect(!PlaybackPolicy.acceptsDuration(600, holdsTimeline: true, engineReloading: false))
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

    /// 被取代的 seek 可能与最终目标很接近，不能只凭位置判定跳转完成。
    @Test func onlyARealEndOfTheSeekOpensTheLandingGate() {
        func event(_ outcome: SeekEvent.Outcome, target: Double = 100) -> SeekEvent {
            SeekEvent(id: 1, origin: .programmatic, outcome: outcome, target: target)
        }
        #expect(PlaybackPolicy.endsLanding(event(.landed(renderedTime: 99.8)), target: 100))
        #expect(PlaybackPolicy.endsLanding(event(.stalled), target: 100))
        #expect(PlaybackPolicy.endsLanding(event(.rejected(.noActiveSession)), target: 100))
        #expect(!PlaybackPolicy.endsLanding(event(.superseded, target: 99.8), target: 100))
        #expect(!PlaybackPolicy.endsLanding(event(.began), target: 100))
        #expect(!PlaybackPolicy.endsLanding(event(.landed(renderedTime: 40), target: 40), target: 100))
    }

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
        phase: PlayerPhase = .ready, voiceOverRunning: Bool = false
    ) -> Bool {
        PlaybackPolicy.autoHides(
            controlsVisible: controlsVisible, isPlaying: isPlaying, isScrubbing: isScrubbing, panelOpen: panelOpen,
            phase: phase, voiceOverRunning: voiceOverRunning)
    }
}
