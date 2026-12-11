import Testing

@testable import Moov

struct SkipAccumulatorTests {
    @Test func tapsInsideTheWindowAddUp() {
        var accumulator = SkipAccumulator()
        #expect(accumulator.register(.forward, step: 10, at: 0) == 10)
        #expect(accumulator.register(.forward, step: 10, at: 0.5) == 20)
        // 窗口从最近一次点击起算，不是从第一次。
        #expect(accumulator.register(.forward, step: 10, at: 1.0) == 30)
    }

    @Test func everyTapAfterADoubleTapAddsAStep() {
        var accumulator = SkipAccumulator()
        // 第一下点击不在窗口内，交给双击识别；双击触发后第 3、4、5 下各加一档。
        #expect(accumulator.continuation(in: .right, at: 0) == nil)
        #expect(accumulator.register(.forward, step: 10, at: 0.2) == 10)
        var totals: [Int] = []
        for time in [0.4, 0.6, 0.8] {
            guard let direction = accumulator.continuation(in: .right, at: time) else { break }
            totals.append(accumulator.register(direction, step: 10, at: time))
        }
        #expect(totals == [20, 30, 40])
    }

    @Test func continuationIgnoresTheMiddleAndTheOtherSide() {
        var accumulator = SkipAccumulator()
        _ = accumulator.register(.backward, step: 10, at: 0)
        #expect(accumulator.continuation(in: .left, at: 0.3) == .backward)
        #expect(accumulator.continuation(in: .middle, at: 0.3) == nil)
        #expect(accumulator.continuation(in: .right, at: 0.3) == nil)
        #expect(accumulator.continuation(in: .left, at: 0.7) == nil)
    }

    @Test func continuesOnlyOnTheSameSideInsideTheWindow() {
        var accumulator = SkipAccumulator()
        #expect(!accumulator.continues(.forward, at: 0))
        _ = accumulator.register(.forward, step: 10, at: 0)
        #expect(accumulator.continues(.forward, at: 0.6))
        #expect(!accumulator.continues(.forward, at: 0.7))
        #expect(!accumulator.continues(.backward, at: 0.1))
    }

    @Test func tapAfterTheWindowStartsOver() {
        var accumulator = SkipAccumulator()
        _ = accumulator.register(.backward, step: 10, at: 0)
        #expect(accumulator.register(.backward, step: 10, at: 0.7) == 10)
    }

    @Test func changingDirectionStartsOver() {
        var accumulator = SkipAccumulator()
        _ = accumulator.register(.forward, step: 10, at: 0)
        _ = accumulator.register(.forward, step: 10, at: 0.2)
        #expect(accumulator.register(.backward, step: 10, at: 0.4) == 10)
        #expect(accumulator.register(.backward, step: 10, at: 0.6) == 20)
    }
}
