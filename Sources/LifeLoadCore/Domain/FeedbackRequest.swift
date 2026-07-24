import Foundation

public struct FeedbackRequest: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let eventID: String
    public let eventTitle: String
    public let startDate: Date
    public let endDate: Date
    public var category: EventCategory
    public let createdAt: Date

    public init(
        event: CalendarEventSnapshot,
        category: EventCategory? = nil,
        createdAt: Date = Date()
    ) {
        self.id = event.id
        self.eventID = event.id
        self.eventTitle = event.title
        self.startDate = event.startDate
        self.endDate = event.endDate
        self.category = category ?? EventCategory.inferred(from: event)
        self.createdAt = createdAt
    }

    public var durationMinutes: Int {
        max(0, Int(endDate.timeIntervalSince(startDate) / 60))
    }
}

public struct MorningCheckIn: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let energy: Int
    public let stress: Int
    public let soreness: Int
    public let sleepQuality: Int
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        energy: Int,
        stress: Int,
        soreness: Int,
        sleepQuality: Int,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.energy = min(10, max(0, energy))
        self.stress = min(10, max(0, stress))
        self.soreness = min(10, max(0, soreness))
        self.sleepQuality = min(10, max(0, sleepQuality))
        self.createdAt = createdAt
    }
}
