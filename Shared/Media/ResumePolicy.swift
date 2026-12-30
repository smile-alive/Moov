import Foundation

enum ResumePolicy {
    static let minimumPosition: Double = 5
    static let finishedRemaining: Double = 30

    static func startPosition(saved: Double, duration: Double) -> Double {
        guard saved.isFinite, duration.isFinite,
            saved >= minimumPosition,
            duration - saved >= finishedRemaining
        else { return 0 }
        return saved
    }
}
