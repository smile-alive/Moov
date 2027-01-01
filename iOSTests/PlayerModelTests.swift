import AetherEngine
import CoreGraphics
import Foundation
import SwiftData
import Testing

@testable import Moov

@MainActor
struct PlayerModelTests {
    @Test func missingFileFailsAsMissing() async throws {
        let model = try PlayerFixture(url: URL(filePath: "/missing/Movie.mkv")).makeModel()
        await model.start()
        #expect(model.phase == .failed(.fileMissing))
        #expect(model.playbackFailures == 1)
    }

    @Test func puttingAFingerBackDoesNotMoveThePicture() throws {
        let model = try PlayerFixture(url: URL(filePath: "/missing/Movie.mkv")).makeModel()
        model.containerResized(from: .zero, to: CGSize(width: 400, height: 800))
        model.pinchChanged(scale: 1, anchor: .zero)
        model.pinchChanged(scale: 3, anchor: CGPoint(x: 50, y: 0))
        #expect(model.zoomScale == 3)
        #expect(model.zoomOffset == CGSize(width: 50, height: 0))

        let replaced = CGPoint(x: -100, y: -120)
        model.pinchResumed(at: replaced)
        model.pinchChanged(scale: 1, anchor: replaced)
        #expect(model.zoomScale == 3)
        #expect(model.zoomOffset == CGSize(width: 50, height: 0))
    }
}

/// 用真实视频走一遍加载、跳转、播完和续播。`make test` 默认用 `Samples/Coastline.mp4`，可用 `SAMPLE=<视频路径>` 换片。
@MainActor
@Suite(.serialized, .enabled(if: PlayerFixture.sample != nil, "set SAMPLE to a video longer than two minutes"))
struct PlayerModelPlaybackTests {
    private let fixture: PlayerFixture

    init() throws {
        fixture = try PlayerFixture(url: #require(PlayerFixture.sample))
    }

    private func playingModel() async throws -> PlayerModel {
        let model = fixture.makeModel()
        await model.start()
        try #require(model.phase == .ready)
        try #require(await waits { model.isPlaying && model.duration > 120 && model.engine.currentTime > 0 })
        return model
    }

    /// 跳转落地后引擎继续播放，时钟会略微超过目标。
    private func lands(_ model: PlayerModel, at target: Double) async -> Bool {
        await waits { (target - 1...target + 5).contains(model.engine.currentTime) }
    }

    private func jump(_ model: PlayerModel, to target: Double) {
        model.scrubBegan()
        model.scrubChanged(to: target)
        model.scrubEnded(commit: true)
    }

    @Test func playbackAdvancesTheClock() async throws {
        let model = try await playingModel()
        defer { model.close() }
        let start = model.currentTime
        #expect(await waits { model.currentTime > start + 0.5 })
        #expect((model.videoAspect ?? 0) > 0)
        #expect(!model.mediaInfo.isEmpty)
    }

    @Test func quickSkipsAddUpFromTheLastTarget() async throws {
        let model = try await playingModel()
        defer { model.close() }
        let start = model.currentTime
        model.skip(.forward, seconds: 10, accumulatedTotal: 10)
        model.skip(.forward, seconds: 10, accumulatedTotal: 20)
        // 分两次加，浮点舍入才和连续两次跳转一致。
        #expect(model.currentTime == start + 10 + 10)
        #expect(model.hud == .skip(direction: .forward, totalSeconds: 20))
        #expect(await lands(model, at: start + 20))
    }

    @Test func cancelledScrubReturnsToTheOrigin() async throws {
        let model = try await playingModel()
        defer { model.close() }
        jump(model, to: 30)
        #expect(await lands(model, at: 30))

        model.scrubBegan()
        let origin = model.currentTime
        model.scrubChanged(to: 90)
        #expect(model.currentTime == 90)
        model.scrubEnded(commit: false)
        #expect(model.currentTime == origin)
        #expect(await lands(model, at: origin))
    }

    @Test func skippingBackAfterTheEndResumesPlayback() async throws {
        let model = try await playingModel()
        defer { model.close() }
        jump(model, to: model.duration - 2)
        try #require(await waits { model.phase == .ended })
        #expect(fixture.record.position == model.duration)
        #expect(!model.acceptsSkip(.forward))

        let target = model.currentTime - 10
        model.skip(.backward, seconds: 10, accumulatedTotal: 10)
        #expect(await waits { model.phase == .ready && model.isPlaying })
        #expect(await lands(model, at: target))
    }

    @Test func pausingDuringASeekIsKept() async throws {
        let model = try await playingModel()
        defer { model.close() }
        jump(model, to: 60)
        // 软解跳转只要几毫秒，按 50 毫秒轮询会错过。
        let deadline = ContinuousClock.now + .seconds(5)
        while model.engine.state != .seeking, ContinuousClock.now < deadline { await Task.yield() }
        try #require(model.engine.state == .seeking)
        model.togglePlayPause()
        #expect(!model.isPlaying)
        #expect(await waits { model.engine.state == .paused })
        #expect(!model.isPlaying)
    }

    /// 提示从切换前的图标变到现在的状态，引擎要在同一次调用里给出新状态。
    @Test func togglingWithHiddenControlsFlashesTheChange() async throws {
        let model = try await playingModel()
        defer { model.close() }
        if model.controlsVisible { model.handleSingleTap() }
        try #require(!model.controlsVisible)
        model.togglePlayPause()
        #expect(model.hud == .playPause(wasPlaying: true))
        #expect(!model.isPlaying)
        model.togglePlayPause()
        #expect(model.hud == .playPause(wasPlaying: false))
        #expect(model.isPlaying)
    }

    @Test func reopeningResumesFromTheSavedPosition() async throws {
        let first = try await playingModel()
        jump(first, to: 60)
        #expect(await lands(first, at: 60))
        first.close()
        let saved = fixture.record.position
        #expect((59...66).contains(saved))

        let second = try await playingModel()
        defer { second.close() }
        #expect(await lands(second, at: saved))
    }

    @Test func speedBoostEndsWithTheChosenRate() async throws {
        let model = try await playingModel()
        defer { model.close() }
        model.speedBoostBegan()
        #expect(model.isSpeedBoosted)
        #expect(model.hud == .speed)
        model.playbackRate = 1.5
        model.speedBoostEnded()
        #expect(!model.isSpeedBoosted)
        #expect(model.hud == nil)
        #expect(model.playbackRate == 1.5)
    }
}

@MainActor
private struct PlayerFixture {
    /// xcodebuild 会去掉 `TEST_RUNNER_` 前缀再传给测试进程。
    nonisolated static let sample = ProcessInfo.processInfo.environment["MOOV_SAMPLE_VIDEO"].map { URL(filePath: $0) }

    let engine: AetherEngine
    let store: PlaybackStore
    let file: VideoFile
    var record: PlaybackRecord { store.record(for: file) }

    init(url: URL) throws {
        engine = try AetherEngine()
        engine.volume = 0
        file = VideoFile(url: url)
        store = PlaybackStore(
            container: try ModelContainer(
                for: PlaybackRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
    }

    func makeModel() -> PlayerModel { PlayerModel(engine: engine, file: file, store: store) }
}

@MainActor
private func waits(for condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(15)
    while !condition() {
        guard ContinuousClock.now < deadline, (try? await Task.sleep(for: .milliseconds(50))) != nil else {
            return false
        }
    }
    return true
}
