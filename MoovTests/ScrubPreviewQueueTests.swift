import Testing

@testable import Moov

struct ScrubPreviewQueueTests {
    @Test func firstRequestStartsAtOnce() {
        var queue = ScrubPreviewQueue()

        #expect(queue.request(10) == 10)
    }

    @Test func requestsDuringADecodeWaitAndOnlyTheNewestSurvives() {
        var queue = ScrubPreviewQueue()
        _ = queue.request(10)

        #expect(queue.request(11) == nil)
        #expect(queue.request(12) == nil)
        #expect(queue.finished() == 12)
        #expect(queue.request(13) == nil)
        #expect(queue.finished() == 13)
    }

    @Test func idleAgainOnceNothingWaits() {
        var queue = ScrubPreviewQueue()
        _ = queue.request(10)

        #expect(queue.finished() == nil)
        #expect(queue.request(20) == 20)
    }
}
