import Foundation

public enum WakeReason: String, Codable, Sendable {
    case morning
    case calendarEventEnded
    case feedbackSubmitted
    case corosUpdated
    case calendarChanged
    case eveningReview
    case userRequested
}
