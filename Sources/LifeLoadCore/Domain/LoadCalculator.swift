import Foundation

public struct LoadCalculator: Sendable {
    public init() {}

    public func sessionLoad(durationMinutes: Int, rpe: Int) -> Int {
        max(0, durationMinutes) * min(10, max(0, rpe))
    }

    public func sessionLoad(for feedback: FeedbackRecord) -> Int {
        guard feedback.completionStatus != .skipped else { return 0 }
        return sessionLoad(durationMinutes: feedback.durationMinutes, rpe: feedback.rpe)
    }
}
