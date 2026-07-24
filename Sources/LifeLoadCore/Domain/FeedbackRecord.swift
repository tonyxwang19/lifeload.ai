import Foundation

public enum EventCompletionStatus: String, Codable, CaseIterable, Sendable {
    case completed
    case partial
    case skipped
}

public enum LoadKind: String, Codable, CaseIterable, Sendable {
    case physical
    case mental
}

public struct FeedbackRecord: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let eventID: String
    public let completionStatus: EventCompletionStatus
    public let loadKind: LoadKind
    public let rpe: Int
    public let durationMinutes: Int
    public let createdAt: Date
    public let occurredAt: Date?

    public init(
        id: UUID = UUID(),
        eventID: String,
        completionStatus: EventCompletionStatus,
        loadKind: LoadKind,
        rpe: Int,
        durationMinutes: Int,
        createdAt: Date = Date(),
        occurredAt: Date? = nil
    ) {
        self.id = id
        self.eventID = eventID
        self.completionStatus = completionStatus
        self.loadKind = loadKind
        self.rpe = min(10, max(0, rpe))
        self.durationMinutes = max(0, durationMinutes)
        self.createdAt = createdAt
        self.occurredAt = occurredAt
    }
}
