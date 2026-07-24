import Foundation

public struct CorosSnapshotMapper: Sendable {
    public init() {}

    public func makeSnapshot(
        from payloads: [String: [String]],
        capturedAt: Date = Date()
    ) -> CorosSnapshot {
        let decoded = payloads.mapValues { blocks in
            blocks.compactMap(Self.decodeJSON)
        }

        let sleepMinutesFromJSON = firstNumber(
            in: decoded["querySleepData"] ?? [],
            keys: ["totalSleepMinutes", "sleepMinutes", "totalSleepTime", "sleepDuration", "duration"]
        ).map(Self.minutesFromSleepValue)
        let sleepMinutes = sleepMinutesFromJSON
            ?? Self.latestSleepMinutes(in: payloads["querySleepData"] ?? [])

        let hrvFromJSON = firstNumber(
            in: (decoded["querySleepHrv"] ?? []) + (decoded["queryDailyHealthData"] ?? []),
            keys: ["averageHrv", "avgHrv", "sleepHrv", "hrv", "rmssd"]
        )
        let hrv = hrvFromJSON
            ?? Self.latestHRV(in: payloads["querySleepHrv"] ?? [])
            ?? Self.dailyHealthHRVBaseline(in: payloads["queryDailyHealthData"] ?? [])

        let restingHeartRateFromJSON = firstNumber(
            in: (decoded["queryRestingHeartRate"] ?? []) + (decoded["queryDailyHealthData"] ?? []),
            keys: ["restingHeartRate", "restingHr", "restHr", "rhr"]
        )
        let restingHeartRate = restingHeartRateFromJSON
            ?? Self.latestRestingHeartRate(in: payloads["queryRestingHeartRate"] ?? [])
            ?? Self.dailyHealthRestingHeartRate(in: payloads["queryDailyHealthData"] ?? [])

        let recoveryScoreFromJSON = firstNumber(
            in: decoded["queryRecoveryStatus"] ?? [],
            keys: ["recoveryScore", "recovery", "score"]
        ).map { Int($0.rounded()) }
        let recoveryScore = recoveryScoreFromJSON
            ?? Self.currentRecoveryScore(in: payloads["queryRecoveryStatus"] ?? [])

        let recovery: RecoverySnapshot?
        if sleepMinutes != nil || hrv != nil || restingHeartRate != nil || recoveryScore != nil {
            recovery = RecoverySnapshot(
                capturedAt: capturedAt,
                sleepMinutes: sleepMinutes,
                hrvMilliseconds: hrv,
                restingHeartRate: restingHeartRate,
                recoveryScore: recoveryScore
            )
        } else {
            recovery = nil
        }

        let workoutRoots = decoded["querySportRecords"] ?? []
        return CorosSnapshot(
            capturedAt: capturedAt,
            recovery: recovery,
            recentWorkouts: workouts(
                in: workoutRoots,
                textBlocks: payloads["querySportRecords"] ?? []
            )
        )
    }

    private static func decodeJSON(_ text: String) -> CorosValue? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var candidates = [trimmed]
        if let start = trimmed.firstIndex(of: "{"), let end = trimmed.lastIndex(of: "}") {
            candidates.append(String(trimmed[start...end]))
        }
        if let start = trimmed.firstIndex(of: "["), let end = trimmed.lastIndex(of: "]") {
            candidates.append(String(trimmed[start...end]))
        }

        for candidate in candidates {
            guard let data = candidate.data(using: .utf8) else { continue }
            if let value = try? JSONDecoder().decode(CorosValue.self, from: data) {
                return value
            }
        }
        return nil
    }

    private func firstNumber(in roots: [CorosValue], keys: [String]) -> Double? {
        let normalizedKeys = Set(keys.map(Self.normalize))
        for root in roots {
            if let value = Self.findNumber(in: root, keys: normalizedKeys) {
                return value
            }
        }
        return nil
    }

    private static func findNumber(in value: CorosValue, keys: Set<String>) -> Double? {
        switch value {
        case .object(let object):
            for (key, child) in object where keys.contains(normalize(key)) {
                if let number = numericValue(child) { return number }
            }
            for child in object.values {
                if let number = findNumber(in: child, keys: keys) { return number }
            }
        case .array(let array):
            for child in array {
                if let number = findNumber(in: child, keys: keys) { return number }
            }
        default:
            break
        }
        return nil
    }

    private func workouts(
        in roots: [CorosValue],
        textBlocks: [String]
    ) -> [CorosWorkoutSnapshot] {
        var snapshots: [CorosWorkoutSnapshot] = []
        for root in roots {
            Self.collectWorkoutCandidates(from: root, into: &snapshots)
        }
        for text in textBlocks {
            snapshots.append(contentsOf: Self.textWorkouts(in: text))
        }

        var seen: Set<String> = []
        return snapshots
            .sorted { $0.startedAt > $1.startedAt }
            .filter { seen.insert($0.id).inserted }
    }

    private static func collectWorkoutCandidates(
        from value: CorosValue,
        into snapshots: inout [CorosWorkoutSnapshot]
    ) {
        switch value {
        case .object(let object):
            if let snapshot = workout(from: object) {
                snapshots.append(snapshot)
                return
            }
            for child in object.values {
                collectWorkoutCandidates(from: child, into: &snapshots)
            }
        case .array(let values):
            for child in values {
                collectWorkoutCandidates(from: child, into: &snapshots)
            }
        default:
            break
        }
    }

    private static func workout(from object: [String: CorosValue]) -> CorosWorkoutSnapshot? {
        guard let id = string(in: object, keys: ["activityId", "sportId", "recordId", "id"]),
              let startedAt = date(in: object, keys: ["startTime", "startedAt", "startDate", "sportDate"]),
              let durationValue = number(in: object, keys: ["durationSeconds", "duration", "totalTime", "exerciseTime"])
        else {
            return nil
        }

        let durationMinutes: Int
        if object.keys.contains(where: { normalize($0).contains("second") }) || durationValue > 1_440 {
            durationMinutes = max(1, Int((durationValue / 60).rounded()))
        } else {
            durationMinutes = max(1, Int(durationValue.rounded()))
        }

        return CorosWorkoutSnapshot(
            id: id,
            startedAt: startedAt,
            durationMinutes: durationMinutes,
            averageHeartRate: number(
                in: object,
                keys: ["averageHeartRate", "avgHeartRate", "avgHr"]
            ).map { Int($0.rounded()) },
            sportName: string(in: object, keys: ["sportName", "sportTypeName", "activityName", "name"])
        )
    }

    private static func string(in object: [String: CorosValue], keys: [String]) -> String? {
        let keys = Set(keys.map(normalize))
        for (key, value) in object where keys.contains(normalize(key)) {
            switch value {
            case .string(let string): return string
            case .int(let integer): return String(integer)
            default: continue
            }
        }
        return nil
    }

    private static func number(in object: [String: CorosValue], keys: [String]) -> Double? {
        let keys = Set(keys.map(normalize))
        for (key, value) in object where keys.contains(normalize(key)) {
            if let number = numericValue(value) { return number }
        }
        return nil
    }

    private static func date(in object: [String: CorosValue], keys: [String]) -> Date? {
        let keys = Set(keys.map(normalize))
        for (key, value) in object where keys.contains(normalize(key)) {
            switch value {
            case .int(let integer):
                return epochDate(Double(integer))
            case .double(let double):
                return epochDate(double)
            case .string(let string):
                if let number = Double(string) { return epochDate(number) }
                if let date = ISO8601DateFormatter().date(from: string) { return date }
                for format in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd", "yyyyMMddHHmmss", "yyyyMMdd"] {
                    let formatter = DateFormatter()
                    formatter.locale = Locale(identifier: "en_US_POSIX")
                    formatter.dateFormat = format
                    if let date = formatter.date(from: string) { return date }
                }
            default:
                continue
            }
        }
        return nil
    }

    private static func epochDate(_ value: Double) -> Date {
        Date(timeIntervalSince1970: value > 10_000_000_000 ? value / 1_000 : value)
    }

    private static func numericValue(_ value: CorosValue) -> Double? {
        switch value {
        case .int(let value): return Double(value)
        case .double(let value): return value
        case .string(let value): return Double(value)
        default: return nil
        }
    }

    private static func minutesFromSleepValue(_ value: Double) -> Int {
        Int((value > 1_440 ? value / 60 : value).rounded())
    }

    private static func latestSleepMinutes(in texts: [String]) -> Int? {
        let hourMinutePattern = "(?im)^\\s*(?:Main\\s*Sleep|Total)\\s*:\\s*([0-9]+)h\\s*([0-9]+)min"
        if let match = allMatches(in: texts, pattern: hourMinutePattern).last,
           let hours = Int(match[0]),
           let minutes = Int(match[1])
        {
            return (hours * 60) + minutes
        }

        let unitPattern = "(?i)(?:sleep\\s*duration|sleep\\s*time|睡眠时长|总睡眠)[^0-9]{0,20}([0-9]+(?:\\.[0-9]+)?)\\s*(hours?|hrs?|h|小时|minutes?|mins?|m|分钟|seconds?|secs?|s|秒)"
        guard let match = allMatches(in: texts, pattern: unitPattern).last,
              let value = Double(match[0])
        else { return nil }
        let unit = match[1].lowercased()
        if unit.hasPrefix("h") || unit == "小时" { return Int((value * 60).rounded()) }
        if unit.hasPrefix("s") || unit == "秒" { return Int((value / 60).rounded()) }
        return Int(value.rounded())
    }

    private static func latestHRV(in texts: [String]) -> Double? {
        numericCapture(
            in: texts,
            pattern: "(?im)^\\s*HRV\\s*Avg\\s*:\\s*([0-9]+(?:\\.[0-9]+)?)\\s*ms",
            takeLast: true
        )
    }

    private static func dailyHealthHRVBaseline(in texts: [String]) -> Double? {
        numericCapture(
            in: texts,
            pattern: "(?i)HRV\\s*Baseline\\s*:\\s*([0-9]+(?:\\.[0-9]+)?)\\s*ms",
            takeLast: false
        )
    }

    private static func latestRestingHeartRate(in texts: [String]) -> Double? {
        numericCapture(
            in: texts,
            pattern: "(?m)^\\s*[0-9]{4}-[0-9]{2}-[0-9]{2}\\s*:\\s*([0-9]+(?:\\.[0-9]+)?)\\s*bpm",
            takeLast: true
        )
    }

    private static func dailyHealthRestingHeartRate(in texts: [String]) -> Double? {
        numericCapture(
            in: texts,
            pattern: "(?i)Resting\\s*HR\\s*:\\s*([0-9]+(?:\\.[0-9]+)?)\\s*bpm",
            takeLast: false
        )
    }

    private static func currentRecoveryScore(in texts: [String]) -> Int? {
        numericCapture(
            in: texts,
            pattern: "(?im)^\\s*Recovery\\s*:\\s*([0-9]+(?:\\.[0-9]+)?)%",
            takeLast: false
        ).map { Int($0.rounded()) }
    }

    private static func numericCapture(
        in texts: [String],
        pattern: String,
        takeLast: Bool
    ) -> Double? {
        let matches = allMatches(in: texts, pattern: pattern)
        let value = takeLast ? matches.last?.first : matches.first?.first
        return value.flatMap(Double.init)
    }

    private static func allMatches(in texts: [String], pattern: String) -> [[String]] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        var results: [[String]] = []
        for text in texts {
            let normalized = normalizedText(text)
            let range = NSRange(normalized.startIndex..<normalized.endIndex, in: normalized)
            for match in expression.matches(in: normalized, range: range) {
                var captures: [String] = []
                for index in 1..<match.numberOfRanges {
                    let captureRange = match.range(at: index)
                    guard captureRange.location != NSNotFound,
                          let range = Range(captureRange, in: normalized)
                    else { continue }
                    captures.append(String(normalized[range]))
                }
                if !captures.isEmpty { results.append(captures) }
            }
        }
        return results
    }

    private static func normalizedText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\\r\\n", with: "\n")
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\r", with: "\n")
    }

    private static func textWorkouts(in text: String) -> [CorosWorkoutSnapshot] {
        let text = normalizedText(text)
        guard let headerExpression = try? NSRegularExpression(
            pattern: "(?m)^\\s*[0-9]+\\.\\s+(.+?)\\s+[—-]\\s+([0-9]{4}-[0-9]{2}-[0-9]{2})\\s*$"
        ) else { return [] }
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let headers = headerExpression.matches(in: text, range: fullRange)
        var snapshots: [CorosWorkoutSnapshot] = []

        for (index, header) in headers.enumerated() {
            let end = index + 1 < headers.count ? headers[index + 1].range.location : fullRange.length
            let sectionRange = NSRange(
                location: header.range.location,
                length: end - header.range.location
            )
            guard let swiftRange = Range(sectionRange, in: text) else { continue }
            let section = String(text[swiftRange])
            let sportName: String? = {
                let range = header.range(at: 1)
                guard range.location != NSNotFound, let swiftRange = Range(range, in: text) else { return nil }
                return String(text[swiftRange])
            }()
            guard let id = capture(in: section, pattern: "(?i)LabelId\\s*:\\s*([0-9]+)"),
                  let timestampText = capture(
                    in: section,
                    pattern: "(?i)startTimestamp\\s*=\\s*([0-9]+)"
                  ),
                  let timestamp = Double(timestampText),
                  let durationText = capture(
                    in: section,
                    pattern: "(?im)^\\s*Duration\\s*:\\s*([0-9]+(?::[0-9]{1,2}){1,2})"
                  ),
                  let durationMinutes = durationMinutes(from: durationText)
            else { continue }

            let heartRate = capture(
                in: section,
                pattern: "(?i)Avg\\s*HR\\s*:\\s*([0-9]+)\\s*bpm"
            ).flatMap(Int.init)
            snapshots.append(CorosWorkoutSnapshot(
                id: id,
                startedAt: epochDate(timestamp),
                durationMinutes: durationMinutes,
                averageHeartRate: heartRate,
                sportName: sportName
            ))
        }
        return snapshots
    }

    private static func capture(in text: String, pattern: String) -> String? {
        allMatches(in: [text], pattern: pattern).first?.first
    }

    private static func durationMinutes(from value: String) -> Int? {
        let components = value.split(separator: ":").compactMap { Int($0) }
        let seconds: Int
        switch components.count {
        case 2:
            seconds = (components[0] * 60) + components[1]
        case 3:
            seconds = (components[0] * 3_600) + (components[1] * 60) + components[2]
        default:
            return nil
        }
        return max(1, Int((Double(seconds) / 60).rounded()))
    }

    private static func normalize(_ value: String) -> String {
        value.lowercased().filter(\.isLetter)
    }
}
