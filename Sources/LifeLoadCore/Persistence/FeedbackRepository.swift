import Foundation

public actor FeedbackRepository {
    private let store: any AppStateStoring

    public init(store: any AppStateStoring) {
        self.store = store
    }

    public func snapshot() async throws -> AppState {
        try await store.load()
    }

    public func exportData() async throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(try await store.load())
    }

    public func clearAll() async throws -> AppState {
        let state = AppState()
        try await store.save(state)
        return state
    }

    @discardableResult
    public func reconcileEndedEvents(
        _ events: [CalendarEventSnapshot],
        now: Date = Date(),
        gracePeriod: TimeInterval = 5 * 60,
        initialLookback: TimeInterval = 24 * 60 * 60
    ) async throws -> AppState {
        var state = try await store.load()
        let cutoff = now.addingTimeInterval(-gracePeriod)
        let isFirstReconciliation = state.feedbackTrackingStartedAt == nil
        let earliest = state.feedbackTrackingStartedAt ?? now.addingTimeInterval(-initialLookback)
        if isFirstReconciliation {
            state.feedbackTrackingStartedAt = earliest
        }
        let pendingIDs = Set(state.pendingFeedback.map(\.eventID))

        let newRequests = events
            .filter { event in
                event.endDate <= cutoff
                    && event.endDate >= earliest
                    && !state.resolvedFeedbackEventIDs.contains(event.id)
                    && !pendingIDs.contains(event.id)
            }
            .map { event in
                FeedbackRequest(
                    event: event,
                    category: state.categoryOverrides[event.id]
                )
            }

        if !newRequests.isEmpty {
            state.pendingFeedback.append(contentsOf: newRequests)
            state.pendingFeedback.sort { $0.endDate < $1.endDate }
            state.lastWakeReason = .calendarEventEnded
        }
        if isFirstReconciliation || !newRequests.isEmpty {
            try await store.save(state)
        }
        return state
    }

    public func submit(
        requestID: String,
        completionStatus: EventCompletionStatus,
        loadKind: LoadKind,
        rpe: Int
    ) async throws -> AppState {
        var state = try await store.load()
        guard let request = state.pendingFeedback.first(where: { $0.id == requestID }) else {
            return state
        }
        state.feedback.append(
            FeedbackRecord(
                eventID: request.eventID,
                completionStatus: completionStatus,
                loadKind: loadKind,
                rpe: rpe,
                durationMinutes: request.durationMinutes,
                occurredAt: request.endDate
            )
        )
        state.pendingFeedback.removeAll { $0.id == requestID }
        state.resolvedFeedbackEventIDs.insert(request.eventID)
        state.lastWakeReason = .feedbackSubmitted
        try await store.save(state)
        return state
    }

    public func submitDualLoad(
        requestID: String,
        physicalRPE: Int,
        mentalRPE: Int
    ) async throws -> AppState {
        var state = try await store.load()
        guard let request = state.pendingFeedback.first(where: { $0.id == requestID }) else {
            return state
        }
        for (kind, rpe) in [(LoadKind.physical, physicalRPE), (.mental, mentalRPE)] {
            state.feedback.append(
                FeedbackRecord(
                    eventID: request.eventID,
                    completionStatus: .completed,
                    loadKind: kind,
                    rpe: rpe,
                    durationMinutes: request.durationMinutes,
                    occurredAt: request.endDate
                )
            )
        }
        state.pendingFeedback.removeAll { $0.id == requestID }
        state.resolvedFeedbackEventIDs.insert(request.eventID)
        state.lastWakeReason = .feedbackSubmitted
        try await store.save(state)
        return state
    }

    public func skip(requestID: String) async throws -> AppState {
        var state = try await store.load()
        guard let request = state.pendingFeedback.first(where: { $0.id == requestID }) else {
            return state
        }
        state.pendingFeedback.removeAll { $0.id == requestID }
        state.resolvedFeedbackEventIDs.insert(request.eventID)
        try await store.save(state)
        return state
    }

    public func updateCategory(eventID: String, category: EventCategory) async throws -> AppState {
        var state = try await store.load()
        state.categoryOverrides[eventID] = category
        if let index = state.pendingFeedback.firstIndex(where: { $0.eventID == eventID }) {
            state.pendingFeedback[index].category = category
        }
        try await store.save(state)
        return state
    }

    public func updateFlexibility(
        eventID: String,
        flexibility: EventFlexibility
    ) async throws -> AppState {
        var state = try await store.load()
        state.eventFlexibility[eventID] = flexibility
        try await store.save(state)
        return state
    }

    public func saveMorningCheckIn(
        energy: Int,
        stress: Int,
        soreness: Int,
        sleepQuality: Int
    ) async throws -> AppState {
        var state = try await store.load()
        state.morningCheckIns.append(
            MorningCheckIn(
                energy: energy,
                stress: stress,
                soreness: soreness,
                sleepQuality: sleepQuality
            )
        )
        state.lastWakeReason = .morning
        try await store.save(state)
        return state
    }

    public func recordCorosSnapshot(
        _ snapshot: CorosSnapshot,
        calendar: Calendar = .current
    ) async throws -> AppState {
        var state = try await store.load()
        state.corosSnapshots.removeAll {
            calendar.isDate($0.capturedAt, inSameDayAs: snapshot.capturedAt)
        }
        state.corosSnapshots.append(snapshot)
        let cutoff = calendar.date(byAdding: .day, value: -35, to: snapshot.capturedAt) ?? .distantPast
        state.corosSnapshots = state.corosSnapshots
            .filter { $0.capturedAt >= cutoff }
            .sorted { $0.capturedAt < $1.capturedAt }
        state.healthDataAverages = .calculate(from: state.corosSnapshots)
        try await store.save(state)
        return state
    }

}
