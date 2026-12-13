import AetherEngine
import Foundation
import SwiftData
import Testing

@testable import Moov

@MainActor
struct SubtitleModelTests {
    private let container: ModelContainer
    private let store: PlaybackStore
    private let record: PlaybackRecord
    private let file = VideoFile(url: URL(filePath: "/Library/Movie.mkv"))

    init() throws {
        container = try ModelContainer(
            for: PlaybackRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        store = PlaybackStore(container: container)
        record = store.record(for: file)
        store.save()
    }

    private func loadedModel() throws -> SubtitleModel {
        let model = SubtitleModel(engine: try AetherEngine())
        model.sessionDidLoad(file: file, record: record, store: store)
        return model
    }

    private var hasUnsavedChanges: Bool { container.mainContext.hasChanges }

    @Test func offsetIsSavedOnceAdjustingStops() async throws {
        let model = try loadedModel()

        model.setOffset(0.5)
        model.setOffset(1.5)
        #expect(model.offset == 1.5)
        #expect(record.subtitleOffset == 1.5)
        #expect(hasUnsavedChanges)

        let deadline = ContinuousClock.now + .seconds(5)
        while hasUnsavedChanges, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(!hasUnsavedChanges)
    }

    @Test func pendingOffsetIsSavedWhenSessionEnds() throws {
        let model = try loadedModel()

        model.setOffset(-2)
        #expect(hasUnsavedChanges)
        model.sessionWillEnd()

        #expect(!hasUnsavedChanges)
        #expect(record.subtitleOffset == -2)
        #expect(!model.isSessionLoaded)
    }

    @Test func offsetIsRestoredAndClampedOnLoad() throws {
        record.subtitleOffset = 99

        let model = try loadedModel()

        #expect(model.offset == SubtitleOffset.limit)
    }

    @Test func turningSubtitlesOffIsSaved() throws {
        let model = try loadedModel()

        model.select(trackID: nil)

        #expect(record.subtitleKey == SubtitleTrackKey.off.rawValue)
        #expect(!hasUnsavedChanges)
    }

    @Test func selectingMissingTrackSavesNothing() throws {
        let model = try loadedModel()

        #expect(!model.select(trackID: 7))

        #expect(record.subtitleKey == nil)
        #expect(!hasUnsavedChanges)
    }

    @Test func everyFailedImportIsCountedEvenWithTheSameMessage() async throws {
        let model = try loadedModel()
        let notSubtitle = URL(filePath: "/Downloads/notes.txt")

        await model.importSubtitle(from: notSubtitle)
        await model.importSubtitle(from: notSubtitle)

        #expect(model.importError != nil)
        #expect(model.importFailures == 2)
        #expect(model.importSuccesses == 0)
    }

    @Test func nothingIsSavedBeforeSessionLoads() throws {
        let model = SubtitleModel(engine: try AetherEngine())

        model.setOffset(1)
        model.select(trackID: nil)

        #expect(model.offset == 0)
        #expect(record.subtitleOffset == 0)
        #expect(record.subtitleKey == nil)
        #expect(!hasUnsavedChanges)
    }
}
