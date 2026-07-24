import Foundation

public struct RecoveryTrend: Equatable, Sendable {
    public let sleepMinutesChange: Int?
    public let hrvPercentChange: Int?
    public let restingHeartRateChange: Int?
    public let recoveryScoreChange: Int?

    public init(
        sleepMinutesChange: Int?,
        hrvPercentChange: Int?,
        restingHeartRateChange: Int?,
        recoveryScoreChange: Int?
    ) {
        self.sleepMinutesChange = sleepMinutesChange
        self.hrvPercentChange = hrvPercentChange
        self.restingHeartRateChange = restingHeartRateChange
        self.recoveryScoreChange = recoveryScoreChange
    }

    public var hasComparison: Bool {
        sleepMinutesChange != nil || hrvPercentChange != nil
            || restingHeartRateChange != nil || recoveryScoreChange != nil
    }
}

public struct RecoveryTrendCalculator: Sendable {
    public init() {}

    public func compareRecentSevenDaysToBaseline(
        _ snapshots: [CorosSnapshot],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> RecoveryTrend {
        let recentStart = calendar.date(byAdding: .day, value: -7, to: now) ?? .distantPast
        let baselineStart = calendar.date(byAdding: .day, value: -28, to: now) ?? .distantPast
        let recent = snapshots.filter { $0.capturedAt >= recentStart && $0.capturedAt <= now }
        let baseline = snapshots.filter { $0.capturedAt >= baselineStart && $0.capturedAt < recentStart }

        return RecoveryTrend(
            sleepMinutesChange: difference(
                recent.compactMap { $0.recovery?.sleepMinutes.map(Double.init) },
                baseline.compactMap { $0.recovery?.sleepMinutes.map(Double.init) }
            ),
            hrvPercentChange: percentDifference(
                recent.compactMap { $0.recovery?.hrvMilliseconds },
                baseline.compactMap { $0.recovery?.hrvMilliseconds }
            ),
            restingHeartRateChange: difference(
                recent.compactMap { $0.recovery?.restingHeartRate },
                baseline.compactMap { $0.recovery?.restingHeartRate }
            ),
            recoveryScoreChange: difference(
                recent.compactMap { $0.recovery?.recoveryScore.map(Double.init) },
                baseline.compactMap { $0.recovery?.recoveryScore.map(Double.init) }
            )
        )
    }

    private func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    private func difference(_ recent: [Double], _ baseline: [Double]) -> Int? {
        guard let recentAverage = average(recent), let baselineAverage = average(baseline) else { return nil }
        return Int((recentAverage - baselineAverage).rounded())
    }

    private func percentDifference(_ recent: [Double], _ baseline: [Double]) -> Int? {
        guard let recentAverage = average(recent),
              let baselineAverage = average(baseline),
              baselineAverage != 0
        else { return nil }
        return Int((((recentAverage - baselineAverage) / baselineAverage) * 100).rounded())
    }
}
