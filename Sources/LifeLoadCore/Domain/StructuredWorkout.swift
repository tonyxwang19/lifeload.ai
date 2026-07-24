import Foundation

public enum WorkoutSegmentKind: String, Codable, Sendable {
    case warmUp
    case work
    case recovery
    case coolDown
}

public struct HeartRateTarget: Codable, Equatable, Sendable {
    public let lowerBound: Int
    public let upperBound: Int

    public init(lowerBound: Int, upperBound: Int) {
        self.lowerBound = lowerBound
        self.upperBound = max(lowerBound, upperBound)
    }
}

public struct WorkoutSegment: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let kind: WorkoutSegmentKind
    public let durationMinutes: Int
    public let repetitions: Int
    public let targetRPE: Int
    public let heartRateTarget: HeartRateTarget?
    public let distanceMeters: Int?
    public let cue: String?

    public init(
        id: UUID = UUID(),
        kind: WorkoutSegmentKind,
        durationMinutes: Int,
        repetitions: Int = 1,
        targetRPE: Int,
        heartRateTarget: HeartRateTarget? = nil,
        distanceMeters: Int? = nil,
        cue: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.durationMinutes = max(0, durationMinutes)
        self.repetitions = max(1, repetitions)
        self.targetRPE = min(10, max(0, targetRPE))
        self.heartRateTarget = heartRateTarget
        self.distanceMeters = distanceMeters.map { max(0, $0) }
        self.cue = cue
    }
}

public struct WorkoutFallbackVariant: Codable, Equatable, Sendable {
    public let name: String
    public let segments: [WorkoutSegment]

    public init(name: String, segments: [WorkoutSegment]) {
        self.name = name
        self.segments = segments
    }
}

public struct StructuredWorkout: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let name: String
    public let purpose: String
    public let scheduledAt: Date
    public let segments: [WorkoutSegment]
    public let successCriteria: String
    public let fallbackVariant: WorkoutFallbackVariant?
    public let reasoningSummary: String

    public init(
        id: UUID = UUID(),
        name: String,
        purpose: String,
        scheduledAt: Date,
        segments: [WorkoutSegment],
        successCriteria: String = "",
        fallbackVariant: WorkoutFallbackVariant? = nil,
        reasoningSummary: String = ""
    ) {
        self.id = id
        self.name = name
        self.purpose = purpose
        self.scheduledAt = scheduledAt
        self.segments = segments
        self.successCriteria = successCriteria
        self.fallbackVariant = fallbackVariant
        self.reasoningSummary = reasoningSummary
    }

    public var estimatedDurationMinutes: Int {
        segments.reduce(0) { $0 + ($1.durationMinutes * $1.repetitions) }
    }

    public var estimatedLoad: Int {
        segments.reduce(0) {
            $0 + ($1.durationMinutes * $1.repetitions * $1.targetRPE)
        }
    }
}
