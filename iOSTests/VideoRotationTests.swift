import AetherEngine
import CoreGraphics
import Foundation
import SwiftData
import Testing
import UIKit

@testable import Moov

private let samples = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Samples/Formats")

struct VideoRotationTests {
    @Test func turnsTransformsIntoClockwiseDegrees() {
        func degrees(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> Int {
            VideoRotation.degrees(of: CGAffineTransform(a: a, b: b, c: c, d: d, tx: 0, ty: 0))
        }
        #expect(degrees(1, 0, 0, 1) == 0)
        #expect(degrees(0, 1, -1, 0) == 90)
        #expect(degrees(-1, 0, 0, -1) == 180)
        #expect(degrees(0, -1, 1, 0) == 270)
    }

    @Test func rotatesImagesClockwise() throws {
        let image = try #require(
            bitmap(width: 2, height: 1) { context in
                context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
                context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
                context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
                context.fill(CGRect(x: 1, y: 0, width: 1, height: 1))
            })
        let rotated = VideoRotation.upright(image, degrees: 90)
        #expect((rotated.width, rotated.height) == (1, 2))
        #expect(try color(of: rotated, x: 0.5, y: 0.25).red > 200)
        #expect(try color(of: rotated, x: 0.5, y: 0.75).blue > 200)
    }

    @Test func convertsWidthsAndSkipsFramesAlreadyUpright() {
        #expect(VideoRotation.decodeWidth(upright: 480, width: 1920, height: 1080, degrees: 90) == 853)
        #expect(VideoRotation.decodeWidth(upright: 480, width: 1920, height: 1080, degrees: 180) == 480)
        func capture(_ degrees: Int, _ width: Int, _ height: Int) -> Int {
            VideoRotation.captureDegrees(
                degrees, imageWidth: width, imageHeight: height, sourceWidth: 640, sourceHeight: 360)
        }
        #expect(capture(90, 640, 360) == 90)
        #expect(capture(90, 360, 640) == 0)
        #expect(capture(180, 640, 360) == 180)
    }

    @Test func onScreenAspectFollowsWhatIsShown() {
        func aspect(_ rotation: Int, _ presentation: CGSize?, par: Double = 1) -> CGFloat? {
            DisplayAspect.onScreen(
                rotation: rotation, width: 640, height: 360, pixelAspectRatio: par, presentationSize: presentation)
        }
        let coded: CGFloat = 640.0 / 360
        #expect(aspect(0, CGSize(width: 360, height: 640)) == coded)
        #expect(aspect(90, nil) == coded)
        #expect(aspect(90, .zero) == coded)
        #expect(aspect(90, CGSize(width: 360, height: 640)) == 1 / coded)
        #expect(aspect(90, CGSize(width: 640, height: 360)) == coded)
        #expect(aspect(180, CGSize(width: 640, height: 360)) == coded)
        #expect(aspect(0, nil, par: 2) == coded * 2)
        #expect(DisplayAspect.upright(rotation: 90, width: 640, height: 360, pixelAspectRatio: 1) == 1 / coded)
    }

    @Test func readsThePortraitSample() async {
        #expect(await VideoRotation.read(samples.appending(path: "Portrait.mov")) == 90)
    }

    @Test func portraitThumbnailIsUpright() async throws {
        let (preview, cache) = try await generate("Portrait.mov")
        defer { try? FileManager.default.removeItem(at: cache) }
        let image = try #require(preview.thumbnail?.cgImage)
        // 原片转正后只有 360 宽，取帧不放大。
        #expect((image.width, image.height) == (360, 640))
        #expect(try color(of: image, x: 0.5, y: 0.25).red > 150)
        #expect(try color(of: image, x: 0.5, y: 0.75).blue > 150)
    }

    @Test func lateStartThumbnailIsTakenFromTheFilesOwnTimeline() async throws {
        let (preview, cache) = try await generate("Late Start.mkv")
        defer { try? FileManager.default.removeItem(at: cache) }
        #expect(abs(preview.info.startTime - 100) < 1)
        let image = try #require(preview.thumbnail?.cgImage)
        let pixel = try color(of: image, x: 0.5, y: 0.5)
        #expect(pixel.green > 80 && pixel.red < 80)
    }

    @Test @MainActor func portraitPlaybackKeepsTheCodedAspectButPreviewsUpright() async throws {
        let engine = try AetherEngine()
        engine.volume = 0
        let store = PlaybackStore(
            container: try ModelContainer(
                for: PlaybackRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        let model = PlayerModel(
            engine: engine, file: VideoFile(url: samples.appending(path: "Portrait.mov")), store: store)
        await model.start()
        defer { model.close() }
        try #require(model.phase == .ready)
        #expect(model.videoRotation == 90)
        #expect(abs((model.videoAspect ?? 0) - 16.0 / 9) < 0.01)
        #expect(abs((model.previewAspect ?? 0) - 9.0 / 16) < 0.01)
    }

    private func generate(_ name: String) async throws -> (MediaPreview, URL) {
        let cache = FileManager.default.temporaryDirectory.appending(path: "Preview-\(UUID().uuidString)")
        let video = try LibraryVideo(file: VideoFile(url: samples.appending(path: name)), documents: samples)
        let preview = await MediaPreviewLoader.generate(video, cacheDirectory: cache).preview
        return (try #require(preview), cache)
    }
}

private func bitmap(width: Int, height: Int, draw: (CGContext) -> Void) -> CGImage? {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    guard let context else { return nil }
    draw(context)
    return context.makeImage()
}

/// `x`、`y` 是从左上角起的相对位置。
private func color(of image: CGImage, x: Double, y: Double) throws -> (red: UInt8, green: UInt8, blue: UInt8) {
    let pixel = try #require(
        image.cropping(
            to: CGRect(x: Int(Double(image.width) * x), y: Int(Double(image.height) * y), width: 1, height: 1)))
    var bytes = [UInt8](repeating: 0, count: 4)
    let context = try #require(
        CGContext(
            data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return (bytes[0], bytes[1], bytes[2])
}
