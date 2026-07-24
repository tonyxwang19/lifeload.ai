import Foundation

public struct LifeLoadSummary: Equatable, Sendable {
    public enum Confidence: String, Equatable, Sendable {
        case low
        case medium
        case high
    }

    public let periodDays: Int
    public let physicalLoad: Int
    public let mentalLoad: Int?
    public let totalLoad: Int
    public let physicalSessionCount: Int
    public let mentalSessionCount: Int
    public let confidence: Confidence

    public init(
        periodDays: Int = 7,
        physicalLoad: Int,
        mentalLoad: Int?,
        totalLoad: Int,
        physicalSessionCount: Int,
        mentalSessionCount: Int,
        confidence: Confidence = .low
    ) {
        self.periodDays = periodDays
        self.physicalLoad = physicalLoad
        self.mentalLoad = mentalLoad
        self.totalLoad = totalLoad
        self.physicalSessionCount = physicalSessionCount
        self.mentalSessionCount = mentalSessionCount
        self.confidence = confidence
    }
}

public struct LoadBaselineComparison: Equatable, Sendable {
    public let physicalPercent: Int?
    public let mentalPercent: Int?

    public init(physicalPercent: Int?, mentalPercent: Int?) {
        self.physicalPercent = physicalPercent
        self.mentalPercent = mentalPercent
    }
}

public struct LifeLoadSummaryCalculator: Sendable {
    private let loadCalculator = LoadCalculator()

    public init() {}

    public func sevenDaySummary(
        workouts: [CorosWorkoutSnapshot],
        feedback: [FeedbackRecord] = [],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> LifeLoadSummary {
        summary(days: 7, workouts: workouts, feedback: feedback, now: now, calendar: calendar)
    }

    public func summary(
        days: Int,
        workouts: [CorosWorkoutSnapshot],
        feedback: [FeedbackRecord] = [],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> LifeLoadSummary {
        let safeDays = max(1, days)
        let start = calendar.date(byAdding: .day, value: -safeDays, to: now) ?? .distantPast
        let recentFeedback = feedback.filter {
            let occurredAt = $0.occurredAt ?? $0.createdAt
            return occurredAt >= start && occurredAt <= now
        }
        let physicalFeedback = recentFeedback.filter { $0.loadKind == .physical }
        let mentalFeedback = recentFeedback.filter { $0.loadKind == .mental }

        // Until a workout has an explicit post-event RPE, use its average HR as a
        // provisional intensity signal. Submitted physical feedback takes priority.
        let physicalLoad: Int
        let physicalSessionCount: Int
        if physicalFeedback.isEmpty {
            let recentWorkouts = workouts.filter { $0.startedAt >= start && $0.startedAt <= now }
            physicalLoad = recentWorkouts.reduce(0) { total, workout in
                total + loadCalculator.sessionLoad(
                    durationMinutes: workout.durationMinutes,
                    rpe: estimatedRPE(averageHeartRate: workout.averageHeartRate)
                )
            }
            physicalSessionCount = recentWorkouts.count
        } else {
            physicalLoad = physicalFeedback.reduce(0) { $0 + loadCalculator.sessionLoad(for: $1) }
            physicalSessionCount = physicalFeedback.count
        }

        let mentalLoad = mentalFeedback.isEmpty
            ? nil
            : mentalFeedback.reduce(0) { $0 + loadCalculator.sessionLoad(for: $1) }

        let signalCount = physicalSessionCount + mentalFeedback.count
        let confidence: LifeLoadSummary.Confidence = if physicalFeedback.count >= 2 && mentalFeedback.count >= 3 {
            .high
        } else if signalCount > 0 {
            .medium
        } else {
            .low
        }

        return LifeLoadSummary(
            periodDays: safeDays,
            physicalLoad: physicalLoad,
            mentalLoad: mentalLoad,
            totalLoad: physicalLoad + (mentalLoad ?? 0),
            physicalSessionCount: physicalSessionCount,
            mentalSessionCount: mentalFeedback.count,
            confidence: confidence
        )
    }

    public func baselineComparison(
        workouts: [CorosWorkoutSnapshot],
        feedback: [FeedbackRecord],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> LoadBaselineComparison {
        let recentStart = calendar.date(byAdding: .day, value: -7, to: now) ?? .distantPast
        let baselineStart = calendar.date(byAdding: .day, value: -28, to: now) ?? .distantPast
        let recentPhysical = physicalLoad(in: recentStart..<now, workouts: workouts, feedback: feedback)
        let baselinePhysical = physicalLoad(in: baselineStart..<recentStart, workouts: workouts, feedback: feedback)
        let recentMental = mentalLoad(in: recentStart..<now, feedback: feedback)
        let baselineMental = mentalLoad(in: baselineStart..<recentStart, feedback: feedback)

        return LoadBaselineComparison(
            physicalPercent: deviation(recent: recentPhysical / 7, baseline: baselinePhysical / 21),
            mentalPercent: deviation(recent: recentMental / 7, baseline: baselineMental / 21)
        )
    }

    private func physicalLoad(
        in range: Range<Date>,
        workouts: [CorosWorkoutSnapshot],
        feedback: [FeedbackRecord]
    ) -> Int {
        let records = feedback.filter {
            $0.loadKind == .physical && range.contains($0.occurredAt ?? $0.createdAt)
        }
        if !records.isEmpty {
            return records.reduce(0) { $0 + loadCalculator.sessionLoad(for: $1) }
        }
        return workouts
            .filter { range.contains($0.startedAt) }
            .reduce(0) {
                $0 + loadCalculator.sessionLoad(
                    durationMinutes: $1.durationMinutes,
                    rpe: estimatedRPE(averageHeartRate: $1.averageHeartRate)
                )
            }
    }

    private func mentalLoad(in range: Range<Date>, feedback: [FeedbackRecord]) -> Int {
        feedback
            .filter { $0.loadKind == .mental && range.contains($0.occurredAt ?? $0.createdAt) }
            .reduce(0) { $0 + loadCalculator.sessionLoad(for: $1) }
    }

    private func deviation(recent: Int, baseline: Int) -> Int? {
        guard baseline > 0 else { return nil }
        return Int(((Double(recent - baseline) / Double(baseline)) * 100).rounded())
    }

    private func estimatedRPE(averageHeartRate: Int?) -> Int {
        guard let averageHeartRate else { return 4 }
        switch averageHeartRate {
        case ..<100: return 2
        case 100..<120: return 3
        case 120..<140: return 5
        case 140..<160: return 7
        default: return 9
        }
    }
}
