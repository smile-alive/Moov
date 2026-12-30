import CoreGraphics
import Testing

@testable import Moov

struct PanAxisLockTests {
    @Test func staysOpenUnderTenPoints() {
        var lock = PanAxisLock()
        #expect(lock.update(translation: CGPoint(x: 6, y: 6)) == nil)
        #expect(lock.axis == nil)
    }

    @Test func locksToTheDominantAxis() {
        var horizontal = PanAxisLock()
        #expect(horizontal.update(translation: CGPoint(x: 12, y: 3)) == .horizontal)
        var vertical = PanAxisLock()
        #expect(vertical.update(translation: CGPoint(x: -2, y: -11)) == .vertical)
    }

    @Test func neverSwitchesAfterLocking() {
        var lock = PanAxisLock()
        lock.update(translation: CGPoint(x: 12, y: 0))
        #expect(lock.update(translation: CGPoint(x: 12, y: 200)) == .horizontal)
    }

    @Test func remembersTheTranslationAtLockTime() {
        var lock = PanAxisLock()
        lock.update(translation: CGPoint(x: 4, y: 12))
        lock.update(translation: CGPoint(x: 4, y: 90))
        #expect(lock.origin == CGPoint(x: 4, y: 12))
    }
}
