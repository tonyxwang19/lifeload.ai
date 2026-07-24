import Foundation
import Testing
@testable import LifeLoadCore

@Test("session load clamps RPE and multiplies by duration")
func sessionLoadCalculation() {
    let calculator = LoadCalculator()
    #expect(calculator.sessionLoad(durationMinutes: 45, rpe: 7) == 315)
    #expect(calculator.sessionLoad(durationMinutes: 30, rpe: 12) == 300)
    #expect(calculator.sessionLoad(durationMinutes: -5, rpe: 5) == 0)
}

@Test("seven-day LifeLoad combines COROS physical load and submitted mental RPE")
func sevenDayLifeLoadSummary() {
    let now = Date(timeIntervalSince1970: 1_720_080_000)
    let workouts = [
        CorosWorkoutSnapshot(
            id: "run",
            startedAt: now.addingTimeInterval(-86_400),
            durationMinutes: 40,
            averageHeartRate: 148
        ),
        CorosWorkoutSnapshot(
            id: "old",
            startedAt: now.addingTimeInterval(-9 * 86_400),
            durationMinutes: 60,
            averageHeartRate: 170
        )
    ]
    let feedback = FeedbackRecord(
        eventID: "project-work",
        completionStatus: .completed,
        loadKind: .mental,
        rpe: 6,
        durationMinutes: 50,
        createdAt: now.addingTimeInterval(-3_600)
    )

    let summary = LifeLoadSummaryCalculator().sevenDaySummary(
        workouts: workouts,
        feedback: [feedback],
        now: now
    )

    #expect(summary.physicalLoad == 280)
    #expect(summary.mentalLoad == 300)
    #expect(summary.totalLoad == 580)
    #expect(summary.physicalSessionCount == 1)
    #expect(summary.mentalSessionCount == 1)
}

@Test("LifeLoad compares recent daily load with the preceding personal baseline")
func loadBaselineComparison() {
    let now = Date(timeIntervalSince1970: 1_720_080_000)
    let feedback = [
        FeedbackRecord(
            eventID: "recent",
            completionStatus: .completed,
            loadKind: .mental,
            rpe: 10,
            durationMinutes: 70,
            occurredAt: now.addingTimeInterval(-86_400)
        ),
        FeedbackRecord(
            eventID: "baseline",
            completionStatus: .completed,
            loadKind: .mental,
            rpe: 10,
            durationMinutes: 105,
            occurredAt: now.addingTimeInterval(-14 * 86_400)
        )
    ]

    let comparison = LifeLoadSummaryCalculator().baselineComparison(
        workouts: [],
        feedback: feedback,
        now: now
    )

    #expect(comparison.mentalPercent == 100)
}

@Test("recovery trend compares recent values with prior personal history")
func recoveryTrendComparison() {
    let now = Date(timeIntervalSince1970: 1_720_080_000)
    let snapshots = [
        CorosSnapshot(
            capturedAt: now.addingTimeInterval(-2 * 86_400),
            recovery: RecoverySnapshot(sleepMinutes: 480, hrvMilliseconds: 60, restingHeartRate: 48)
        ),
        CorosSnapshot(
            capturedAt: now.addingTimeInterval(-14 * 86_400),
            recovery: RecoverySnapshot(sleepMinutes: 420, hrvMilliseconds: 50, restingHeartRate: 52)
        )
    ]

    let trend = RecoveryTrendCalculator().compareRecentSevenDaysToBaseline(snapshots, now: now)

    #expect(trend.sleepMinutesChange == 60)
    #expect(trend.hrvPercentChange == 20)
    #expect(trend.restingHeartRateChange == -4)
}

@Test("structured workout sums repeated segment duration")
func workoutDurationCalculation() {
    let workout = StructuredWorkout(
        name: "Intervals",
        purpose: "Build aerobic power",
        scheduledAt: Date(),
        segments: [
            WorkoutSegment(kind: .warmUp, durationMinutes: 10, targetRPE: 3),
            WorkoutSegment(kind: .work, durationMinutes: 3, repetitions: 5, targetRPE: 8),
            WorkoutSegment(kind: .recovery, durationMinutes: 2, repetitions: 5, targetRPE: 2),
            WorkoutSegment(kind: .coolDown, durationMinutes: 10, targetRPE: 2)
        ]
    )

    #expect(workout.estimatedDurationMinutes == 45)
    #expect(workout.estimatedLoad == 190)
}

@Test("health averages are persisted and ignore missing COROS values")
func healthAveragesPersistWithState() async throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("lifeload-health-averages-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: fileURL) }
    let store = LocalStateStore(fileURL: fileURL)
    let repository = FeedbackRepository(store: store)
    let dayOne = Date(timeIntervalSince1970: 1_720_080_000)
    let dayTwo = dayOne.addingTimeInterval(86_400)

    _ = try await repository.recordCorosSnapshot(
        CorosSnapshot(
            capturedAt: dayOne,
            recovery: RecoverySnapshot(
                capturedAt: dayOne,
                sleepMinutes: 420,
                hrvMilliseconds: 60,
                restingHeartRate: 50,
                recoveryScore: 80
            )
        )
    )
    _ = try await repository.recordCorosSnapshot(
        CorosSnapshot(
            capturedAt: dayTwo,
            recovery: RecoverySnapshot(
                capturedAt: dayTwo,
                sleepMinutes: 480,
                hrvMilliseconds: 80,
                restingHeartRate: nil,
                recoveryScore: 100
            )
        )
    )

    let saved = try await store.load()
    #expect(saved.healthDataAverages.sleepMinutes == 450)
    #expect(saved.healthDataAverages.hrvMilliseconds == 70)
    #expect(saved.healthDataAverages.restingHeartRate == 50)
    #expect(saved.healthDataAverages.recoveryScore == 90)
    #expect(saved.healthDataAverages.sleepSampleCount == 2)
    #expect(saved.healthDataAverages.restingHeartRateSampleCount == 1)
}

@Test("ended calendar events create one durable feedback request and never duplicate")
func endedEventFeedbackIsIdempotent() async throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("lifeload-feedback-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: fileURL) }
    let repository = FeedbackRepository(store: LocalStateStore(fileURL: fileURL))
    let now = Date(timeIntervalSince1970: 1_720_080_000)
    let event = CalendarEventSnapshot(
        id: "work-1",
        title: "Project Work",
        startDate: now.addingTimeInterval(-7_200),
        endDate: now.addingTimeInterval(-600),
        calendarTitle: "Work",
        isAllDay: false,
        isLifeLoadManaged: false
    )

    _ = try await repository.reconcileEndedEvents([event], now: now)
    var state = try await repository.reconcileEndedEvents([event], now: now)
    #expect(state.pendingFeedback.count == 1)
    #expect(state.pendingFeedback.first?.category == .work)

    state = try await repository.submit(
        requestID: event.id,
        completionStatus: .completed,
        loadKind: .mental,
        rpe: 7
    )
    #expect(state.pendingFeedback.isEmpty)
    #expect(state.feedback.first?.eventID == event.id)
    #expect(LoadCalculator().sessionLoad(for: state.feedback[0]) == 770)

    state = try await repository.reconcileEndedEvents([event], now: now)
    #expect(state.pendingFeedback.isEmpty)
    #expect(state.feedback.count == 1)
}

@Test("skipping feedback records missingness without creating an RPE zero load")
func skippedFeedbackDoesNotBecomeZeroRPE() async throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("lifeload-skip-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: fileURL) }
    let repository = FeedbackRepository(store: LocalStateStore(fileURL: fileURL))
    let now = Date(timeIntervalSince1970: 1_720_080_000)
    let event = CalendarEventSnapshot(
        id: "meeting-1",
        title: "Team meeting",
        startDate: now.addingTimeInterval(-3_600),
        endDate: now.addingTimeInterval(-600),
        calendarTitle: "Work",
        isAllDay: false,
        isLifeLoadManaged: false
    )

    _ = try await repository.reconcileEndedEvents([event], now: now)
    let state = try await repository.skip(requestID: event.id)

    #expect(state.pendingFeedback.isEmpty)
    #expect(state.feedback.isEmpty)
    #expect(state.resolvedFeedbackEventIDs.contains(event.id))
}

@Test("one event feedback stores physical and mental load independently")
func dualLoadFeedback() async throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("lifeload-dual-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: fileURL) }
    let repository = FeedbackRepository(store: LocalStateStore(fileURL: fileURL))
    let now = Date(timeIntervalSince1970: 1_720_080_000)
    let event = CalendarEventSnapshot(
        id: "mixed-event",
        title: "Workshop",
        startDate: now.addingTimeInterval(-4_200),
        endDate: now.addingTimeInterval(-600),
        calendarTitle: "Work",
        isAllDay: false,
        isLifeLoadManaged: false
    )
    _ = try await repository.reconcileEndedEvents([event], now: now)

    let state = try await repository.submitDualLoad(
        requestID: event.id,
        physicalRPE: 3,
        mentalRPE: 8
    )

    #expect(state.feedback.count == 2)
    #expect(state.feedback.first(where: { $0.loadKind == .physical })?.rpe == 3)
    #expect(state.feedback.first(where: { $0.loadKind == .mental })?.rpe == 8)
    #expect(state.pendingFeedback.isEmpty)
}

@Test("mock COROS adapter returns its injected read-only snapshot")
func mockCorosAdapter() async throws {
    let expected = CorosSnapshot(
        recovery: RecoverySnapshot(sleepMinutes: 455, hrvMilliseconds: 52),
        recentWorkouts: [
            CorosWorkoutSnapshot(
                id: "run-1",
                startedAt: Date(timeIntervalSince1970: 1_700_000_000),
                durationMinutes: 42,
                averageHeartRate: 148
            )
        ]
    )
    let client = MockCorosClient(snapshot: expected)

    #expect(try await client.latestSnapshot() == expected)
}

@Test("COROS mapper extracts recovery metrics and activity summaries from nested tool JSON")
func corosSnapshotMapping() throws {
    let payloads = [
        "querySleepData": [#"{"data":{"totalSleepTime":27000}}"#],
        "querySleepHrv": [#"{"data":[{"avgHrv":54.4}]}"#],
        "queryRestingHeartRate": [#"{"result":{"restingHeartRate":49}}"#],
        "queryRecoveryStatus": [#"{"data":{"recoveryScore":82}}"#],
        "querySportRecords": [
            #"{"data":{"records":[{"activityId":"run-42","startTime":1700000000000,"durationSeconds":2520,"avgHeartRate":148}]}}"#
        ]
    ]

    let snapshot = CorosSnapshotMapper().makeSnapshot(
        from: payloads,
        capturedAt: Date(timeIntervalSince1970: 1_800_000_000)
    )

    #expect(snapshot.recovery?.sleepMinutes == 450)
    #expect(snapshot.recovery?.hrvMilliseconds == 54.4)
    #expect(snapshot.recovery?.restingHeartRate == 49)
    #expect(snapshot.recovery?.recoveryScore == 82)
    #expect(snapshot.recentWorkouts.count == 1)
    #expect(snapshot.recentWorkouts.first?.id == "run-42")
    #expect(snapshot.recentWorkouts.first?.durationMinutes == 42)
    #expect(snapshot.recentWorkouts.first?.averageHeartRate == 148)
}

@Test("COROS mapper parses the live text format without mistaking dates or ranges for metrics")
func corosTextSnapshotMapping() {
    let payloads = [
        "querySleepData": ["Sleep Data\\n2026-07-20\\nMain Sleep: 6h 45min\\n2026-07-21\\nMain Sleep: 7h 32min"],
        "querySleepHrv": ["Sleep HRV — 2026-07-15 to 2026-07-21\\nHRV Assessment — Last 7 days\\n2026-07-20:\\n  HRV Avg: 54 ms — Normal\\n2026-07-21:\\n  HRV Avg: 56 ms — Normal"],
        "queryRestingHeartRate": ["Resting Heart Rate — Last 7 days\\n2026-07-19: 49 bpm\\n2026-07-20: 51 bpm\\n2026-07-21: No data"],
        "queryRecoveryStatus": ["Recovery Status\\nRecovery: 100%\\nLevel: Heavy training allowed"],
        "querySportRecords": ["Sport Records — 2026-07-15 to 2026-07-21 (2 records)\\n1. Bouldering — 2026-07-20\\n Time Window: startTimestamp=1720000000000 | endTimestamp=1720004830000\\n Duration: 1:20:30\\n | Avg HR: 98 bpm\\n LabelId: 123456789 | SportType: 900\\n\\n2. Outdoor Run — 2026-07-19\\n Time Window: startTimestamp=1720100000 | endTimestamp=1720102550\\n Duration: 42:30\\n | Avg HR: 148 bpm\\n LabelId: 987654321 | SportType: 100"]
    ]

    let snapshot = CorosSnapshotMapper().makeSnapshot(from: payloads)

    #expect(snapshot.recovery?.sleepMinutes == 452)
    #expect(snapshot.recovery?.hrvMilliseconds == 56)
    #expect(snapshot.recovery?.restingHeartRate == 51)
    #expect(snapshot.recovery?.recoveryScore == 100)
    #expect(snapshot.recentWorkouts.count == 2)
    #expect(snapshot.recentWorkouts.map(\.id) == ["987654321", "123456789"])
    #expect(snapshot.recentWorkouts.map(\.durationMinutes) == [43, 81])
    #expect(snapshot.recentWorkouts.map(\.averageHeartRate) == [148, 98])
    #expect(snapshot.recentWorkouts.map(\.sportName) == ["Outdoor Run", "Bouldering"])
}

@Test("COROS required date arguments are derived from the live MCP schema")
func corosToolArgumentInference() throws {
    let definition = CorosToolDefinition(
        name: "querySportRecords",
        inputSchema: .object([
            "type": .string("object"),
            "required": .array([.string("startDate"), .string("endDate")]),
            "properties": .object([
                "startDate": .object(["type": .string("string")]),
                "endDate": .object(["type": .string("string")])
            ])
        ])
    )
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = Date(timeIntervalSince1970: 1_720_008_000)

    let arguments = try CorosToolArguments.make(for: definition, now: now, calendar: calendar)

    #expect(arguments["startDate"] == .string("2024-06-05"))
    #expect(arguments["endDate"] == .string("2024-07-03"))
}

@Test("COROS sport history covers the latest 28 days")
func corosOptionalToolArgumentInference() throws {
    let definition = CorosToolDefinition(
        name: "querySportRecords",
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "startDay": .object([
                    "type": .string("string"),
                    "description": .string("Date formatted as YYYYMMDD")
                ]),
                "endDay": .object([
                    "type": .string("string"),
                    "description": .string("Date formatted as YYYYMMDD")
                ]),
                "sportType": .object(["type": .string("string")])
            ])
        ])
    )
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = Date(timeIntervalSince1970: 1_720_008_000)

    let arguments = try CorosToolArguments.make(for: definition, now: now, calendar: calendar)

    #expect(arguments["startDay"] == .string("20240605"))
    #expect(arguments["endDay"] == .string("20240703"))
    #expect(arguments["sportType"] == nil)
}

@Test("COROS required nullable filters and days are populated from JSON Schema")
func corosRequiredFilterInference() throws {
    let nullableNumber: CorosValue = .object([
        "anyOf": .array([
            .object(["type": .string("number")]),
            .object(["type": .string("null")])
        ])
    ])
    let definition = CorosToolDefinition(
        name: "querySportRecords",
        inputSchema: .object([
            "type": .string("object"),
            "required": .array([
                .string("days"), .string("sportTypeCodes"), .string("minDistanceKm")
            ]),
            "properties": .object([
                "days": .object(["type": .string("integer")]),
                "sportTypeCodes": .object(["type": .string("array")]),
                "minDistanceKm": nullableNumber
            ])
        ])
    )

    let arguments = try CorosToolArguments.make(for: definition)

    #expect(arguments["days"] == .int(28))
    #expect(arguments["sportTypeCodes"] == .array([]))
    #expect(arguments["minDistanceKm"] == .null)
}

private actor FixtureCorosTransport: CorosMCPTransport {
    func connect() async throws {}
    func disconnect() async {}
    func clearAuthorization() async {}

    func listTools() async throws -> [CorosToolDefinition] {
        [
            CorosToolDefinition(
                name: "querySleepHrv",
                inputSchema: .object(["type": .string("object")])
            )
        ]
    }

    func callTool(name: String, arguments: [String: CorosValue]) async throws -> CorosToolResult {
        CorosToolResult(textBlocks: [#"{"data":{"hrv":61}}"#])
    }
}

@Test("COROS MCP client discovers tools and reads only the supported LifeLoad queries")
func corosMCPClientVerticalSlice() async throws {
    let client = CorosMCPClient(transport: FixtureCorosTransport())

    let info = try await client.connect()
    let snapshot = try await client.latestSnapshot()

    #expect(info.toolCount == 1)
    #expect(info.supportedLifeLoadTools == ["querySleepHrv"])
    #expect(snapshot.recovery?.hrvMilliseconds == 61)
}
