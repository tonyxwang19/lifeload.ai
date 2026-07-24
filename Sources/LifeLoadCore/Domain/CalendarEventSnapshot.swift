import Foundation

public enum EventCategory: String, Codable, CaseIterable, Sendable {
    case training
    case work
    case meeting
    case travel
    case recovery
    case personal
    case unknown

    public var loadKind: LoadKind? {
        switch self {
        case .training: .physical
        case .work, .meeting: .mental
        case .travel, .recovery, .personal, .unknown: nil
        }
    }

    public static func inferred(from event: CalendarEventSnapshot) -> EventCategory {
        let text = "\(event.title) \(event.calendarTitle)".lowercased()
        if containsAny(text, ["run", "running", "跑", "训练", "workout", "gym", "ride", "cycling", "力量"]) {
            return .training
        }
        if containsAny(text, ["work", "工作", "写作", "coding", "项目"]) {
            return .work
        }
        if containsAny(text, ["meeting", "sync", "1:1", "会议", "复盘", "面试"]) {
            return .meeting
        }
        if containsAny(text, ["flight", "train", "travel", "commute", "航班", "高铁", "通勤", "出差"]) {
            return .travel
        }
        if containsAny(text, ["recovery", "rest", "nap", "恢复", "休息", "午睡", "拉伸"]) {
            return .recovery
        }
        return .unknown
    }

    private static func containsAny(_ text: String, _ candidates: [String]) -> Bool {
        candidates.contains { text.contains($0) }
    }

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        // Unknown legacy categories degrade safely instead of breaking local-state decoding.
        self = Self(rawValue: value) ?? .unknown
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public enum EventFlexibility: String, Codable, CaseIterable, Sendable {
    case fixed
    case flexible
}

public struct CalendarEventSnapshot: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let calendarTitle: String
    public let isAllDay: Bool
    public let isLifeLoadManaged: Bool

    public init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        calendarTitle: String,
        isAllDay: Bool,
        isLifeLoadManaged: Bool
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.calendarTitle = calendarTitle
        self.isAllDay = isAllDay
        self.isLifeLoadManaged = isLifeLoadManaged
    }

    public var durationMinutes: Int {
        max(0, Int(endDate.timeIntervalSince(startDate) / 60))
    }
}
