import AetherEngine
import Combine
import CoreGraphics
import Foundation
import SwiftData
import Testing

@testable import Moov

/// 升级引擎后用一批片源核对每种格式都能打开、播放、跳转和取画面。
/// 把片源放进一个目录，用 `TEST_RUNNER_MOOV_MEDIA_DIR=<目录> make test` 运行。没设时跳过。
/// 片源要在 10 秒以上。测到的数据写进这个目录的 `out/matrix.txt`。
@MainActor
@Suite(.serialized, .enabled(if: MediaFolder.root != nil, "set MOOV_MEDIA_DIR to a folder of videos"))
struct MediaFolderTests {
    @Test(.timeLimit(.minutes(15))) func everyFilePlaysAndSeeks() async throws {
        let report = MediaReport("matrix")
        let videos = try MediaFolder.videos()
        try #require(!videos.isEmpty)
        for url in videos {
            let name = Comment(rawValue: url.lastPathComponent)
            report.add("== \(url.lastPathComponent)")
            let session = try await PlaybackSession.open(url)
            let model = session.model
            let engine = session.engine
            defer { model.close() }
            #expect(model.phase == .ready, name)
            guard model.phase == .ready else { continue }

            let start = engine.currentTime
            try await Task.sleep(for: .seconds(2))
            let advanced = engine.currentTime - start
            #expect((1...3).contains(advanced), name)
            report.add(
                "readyMs=\(format(session.readyMs)) advanced=\(format(advanced)) duration=\(format(model.duration)) "
                    + "route=\(engine.videoRoute.rawValue) codec=\(engine.sourceVideoCodecName ?? "-") "
                    + "format=\(engine.sourceVideoFormat) audio=\(engine.audioTracks.map(\.codec))")

            model.togglePlayPause()
            for target in [model.duration * 0.5, model.duration - 3] {
                let landing = await session.seek(to: target, exact: true)
                #expect(abs((landing?.rendered ?? -1) - target) < 0.5, name)
                try await Task.sleep(for: .milliseconds(500))
                let frame = await engine.captureDisplayedFrame()
                let brightest = frame.map { brightestChannel($0.image) } ?? 0
                #expect(brightest > 32, name)
                report.add(
                    "seek \(format(target)) -> \(landing.map { format($0.rendered) } ?? "none") "
                        + "ms=\(landing.map { format($0.ms) } ?? "-") brightest=\(brightest)")
            }
        }
    }
}

@MainActor
struct SubtitleOffsetPlaybackTests {
    @Test func offsetMovesTheCueOnScreen() async throws {
        let samples = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Samples")
        let session = try await PlaybackSession.open(samples.appending(path: "Coastline.mp4"))
        let model = session.model
        defer { model.close() }
        try #require(model.phase == .ready)
        let subtitles = model.subtitles
        let track = subtitles.tracks.first { $0.key == .external(fileName: "Coastline.zh.srt") }
        subtitles.select(trackID: try #require(track).id)
        model.togglePlayPause()

        // 第一条字幕到 59.5 秒，第二条从 60 秒开始。
        let first = "海风从远处的礁石吹过来。"
        let second = "潮水正在慢慢退去。"
        for (time, offset, expected) in [(61.0, 0.0, second), (61, 2, first), (58.5, 0, first), (58.5, -2, second)] {
            subtitles.offset = offset
            _ = await session.seek(to: time, exact: true)
            let deadline = ContinuousClock.now + .seconds(5)
            while text(subtitles.activeCues(at: .now)) != expected, ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(50))
            }
            #expect(text(subtitles.activeCues(at: .now)) == expected, "\(time) s, offset \(offset) s")
        }
    }

    private func text(_ cues: [SubtitleCue]) -> String {
        cues.map { cue in
            switch cue.body {
            case .text(let text): text
            case .richText(let runs): runs.map(\.text).joined()
            case .image: ""
            }
        }.joined()
    }
}

enum MediaFolder {
    /// xcodebuild 会去掉 `TEST_RUNNER_` 前缀再传给测试进程。
    nonisolated static let root = ProcessInfo.processInfo.environment["MOOV_MEDIA_DIR"].map { URL(filePath: $0) }

    static func videos() throws -> [URL] {
        let root = try #require(root)
        return try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter(VideoFile.isVideo)
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}

/// 一次真实加载：独立引擎、内存数据库、静音。
@MainActor
final class PlaybackSession {
    let engine: AetherEngine
    let model: PlayerModel
    /// 从开始加载到引擎发布时长和状态。第一帧可能还没出来，不能当首帧时间用。
    private(set) var readyMs: Double = 0
    private var landed: (rendered: Double, at: ContinuousClock.Instant)?
    private var subscription: AnyCancellable?

    private init(url: URL) throws {
        engine = try AetherEngine()
        engine.volume = 0
        let store = PlaybackStore(
            container: try ModelContainer(
                for: PlaybackRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        model = PlayerModel(engine: engine, file: VideoFile(url: url), store: store)
        subscription = engine.seekEvents.sink { [weak self] event in
            if case .landed(let rendered) = event.outcome { self?.landed = (rendered, .now) }
        }
    }

    static func open(_ url: URL) async throws -> PlaybackSession {
        let session = try PlaybackSession(url: url)
        let began = ContinuousClock.now
        await session.model.start()
        let deadline = ContinuousClock.now + .seconds(20)
        while session.model.phase == .ready, session.model.duration <= 0 || session.engine.state == .loading,
            ContinuousClock.now < deadline
        {
            try await Task.sleep(for: .milliseconds(5))
        }
        session.readyMs = (ContinuousClock.now - began) / .milliseconds(1)
        return session
    }

    func seek(to target: Double, exact: Bool) async -> (rendered: Double, ms: Double)? {
        landed = nil
        let began = ContinuousClock.now
        await engine.seek(to: target, exact: exact)
        let deadline = ContinuousClock.now + .seconds(15)
        while landed == nil, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(2))
        }
        return landed.map { ($0.rendered, ($0.at - began) / .milliseconds(1)) }
    }
}

/// 每写一行就落盘，超时或崩溃时已测的结果还在。
@MainActor
final class MediaReport {
    private let url: URL?
    private var text = ""

    init(_ name: String) {
        let folder = MediaFolder.root?.appending(path: "out", directoryHint: .isDirectory)
        if let folder { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        url = folder?.appending(path: "\(name).txt")
    }

    func add(_ line: String) {
        guard let url else { return }
        text += line + "\n"
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }
}

func format(_ value: Double) -> String { String(format: "%.3f", value) }

/// 缩小后取最亮的通道值，用来判断画面是不是全黑。
private func brightestChannel(_ image: CGImage) -> UInt8 {
    let side = 33
    var data = [UInt8](repeating: 0, count: side * side * 4)
    data.withUnsafeMutableBytes { buffer in
        let context = CGContext(
            data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    }
    return data.enumerated().filter { $0.offset % 4 != 3 }.map(\.element).max() ?? 0
}
