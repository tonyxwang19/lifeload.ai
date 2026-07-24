import Foundation

public struct AppState: Codable, Equatable, Sendable {
    public var feedback: [FeedbackRecord]
    public var lastWakeReason: WakeReason?
    public var pendingFeedback: [FeedbackRequest]
    public var resolvedFeedbackEventIDs: Set<String>
    public var categoryOverrides: [String: EventCategory]
    public var morningCheckIns: [MorningCheckIn]
    public var corosSnapshots: [CorosSnapshot]
    public var healthDataAverages: HealthDataAverages
    public var eventFlexibility: [String: EventFlexibility]
    public var feedbackTrackingStartedAt: Date?

    public init(
        feedback: [FeedbackRecord] = [],
        lastWakeReason: WakeReason? = nil,
        pendingFeedback: [FeedbackRequest] = [],
        resolvedFeedbackEventIDs: Set<String> = [],
        categoryOverrides: [String: EventCategory] = [:],
        morningCheckIns: [MorningCheckIn] = [],
        corosSnapshots: [CorosSnapshot] = [],
        healthDataAverages: HealthDataAverages? = nil,
        eventFlexibility: [String: EventFlexibility] = [:],
        feedbackTrackingStartedAt: Date? = nil
    ) {
        self.feedback = feedback
        self.lastWakeReason = lastWakeReason
        self.pendingFeedback = pendingFeedback
        self.resolvedFeedbackEventIDs = resolvedFeedbackEventIDs
        self.categoryOverrides = categoryOverrides
        self.morningCheckIns = morningCheckIns
        self.corosSnapshots = corosSnapshots
        self.healthDataAverages = healthDataAverages ?? .calculate(from: corosSnapshots)
        self.eventFlexibility = eventFlexibility
        self.feedbackTrackingStartedAt = feedbackTrackingStartedAt
    }

    private enum CodingKeys: String, CodingKey {
        case feedback, lastWakeReason, pendingFeedback
        case resolvedFeedbackEventIDs, categoryOverrides, morningCheckIns
        case corosSnapshots, healthDataAverages
        case eventFlexibility
        case feedbackTrackingStartedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        feedback = try container.decodeIfPresent([FeedbackRecord].self, forKey: .feedback) ?? []
        lastWakeReason = try container.decodeIfPresent(WakeReason.self, forKey: .lastWakeReason)
        pendingFeedback = try container.decodeIfPresent([FeedbackRequest].self, forKey: .pendingFeedback) ?? []
        resolvedFeedbackEventIDs = try container.decodeIfPresent(Set<String>.self, forKey: .resolvedFeedbackEventIDs) ?? []
        categoryOverrides = try container.decodeIfPresent([String: EventCategory].self, forKey: .categoryOverrides) ?? [:]
        morningCheckIns = try container.decodeIfPresent([MorningCheckIn].self, forKey: .morningCheckIns) ?? []
        corosSnapshots = try container.decodeIfPresent([CorosSnapshot].self, forKey: .corosSnapshots) ?? []
        healthDataAverages = try container.decodeIfPresent(
            HealthDataAverages.self,
            forKey: .healthDataAverages
        ) ?? .calculate(from: corosSnapshots)
        eventFlexibility = try container.decodeIfPresent([String: EventFlexibility].self, forKey: .eventFlexibility) ?? [:]
        feedbackTrackingStartedAt = try container.decodeIfPresent(Date.self, forKey: .feedbackTrackingStartedAt)
    }
}

public protocol AppStateStoring: Sendable {
    func load() async throws -> AppState
    func save(_ state: AppState) async throws
}
