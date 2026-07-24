import Foundation

public struct RecoverySnapshot: Codable, Equatable, Sendable {
    public let capturedAt: Date
    public let sleepMinutes: Int?
    public let hrvMilliseconds: Double?
    public let restingHeartRate: Double?
    public let recoveryScore: Int?
    public let energy: Int?
    public let stress: Int?
    public let soreness: Int?
    public let subjectiveSleepQuality: Int?

    public init(
        capturedAt: Date = Date(),
        sleepMinutes: Int? = nil,
        hrvMilliseconds: Double? = nil,
        restingHeartRate: Double? = nil,
        recoveryScore: Int? = nil,
        energy: Int? = nil,
        stress: Int? = nil,
        soreness: Int? = nil,
        subjectiveSleepQuality: Int? = nil
    ) {
        self.capturedAt = capturedAt
        self.sleepMinutes = sleepMinutes
        self.hrvMilliseconds = hrvMilliseconds
        self.restingHeartRate = restingHeartRate
        self.recoveryScore = recoveryScore
        self.energy = energy
        self.stress = stress
        self.soreness = soreness
        self.subjectiveSleepQuality = subjectiveSleepQuality
    }
}

public struct HealthDataAverages: Codable, Equatable, Sendable {
    public let sleepMinutes: Double?
    public let hrvMilliseconds: Double?
    public let restingHeartRate: Double?
    public let recoveryScore: Double?
    public let sleepSampleCount: Int
    public let hrvSampleCount: Int
    public let restingHeartRateSampleCount: Int
    public let recoveryScoreSampleCount: Int

    public init(
        sleepMinutes: Double? = nil,
        hrvMilliseconds: Double? = nil,
        restingHeartRate: Double? = nil,
        recoveryScore: Double? = nil,
        sleepSampleCount: Int = 0,
        hrvSampleCount: Int = 0,
        restingHeartRateSampleCount: Int = 0,
        recoveryScoreSampleCount: Int = 0
    ) {
        self.sleepMinutes = sleepMinutes
        self.hrvMilliseconds = hrvMilliseconds
        self.restingHeartRate = restingHeartRate
        self.recoveryScore = recoveryScore
        self.sleepSampleCount = sleepSampleCount
        self.hrvSampleCount = hrvSampleCount
        self.restingHeartRateSampleCount = restingHeartRateSampleCount
        self.recoveryScoreSampleCount = recoveryScoreSampleCount
    }

    public static func calculate(from snapshots: [CorosSnapshot]) -> Self {
        let sleep = snapshots.compactMap { $0.recovery?.sleepMinutes.map(Double.init) }
        let hrv = snapshots.compactMap { $0.recovery?.hrvMilliseconds }
        let restingHR = snapshots.compactMap { $0.recovery?.restingHeartRate }
        let recovery = snapshots.compactMap { $0.recovery?.recoveryScore.map(Double.init) }
        return Self(
            sleepMinutes: average(sleep),
            hrvMilliseconds: average(hrv),
            restingHeartRate: average(restingHR),
            recoveryScore: average(recovery),
            sleepSampleCount: sleep.count,
            hrvSampleCount: hrv.count,
            restingHeartRateSampleCount: restingHR.count,
            recoveryScoreSampleCount: recovery.count
        )
    }

    private static func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }
}
