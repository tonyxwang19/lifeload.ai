import Foundation

enum CorosToolArguments {
    enum ArgumentError: Error, LocalizedError {
        case unsupportedRequiredField(String)

        var errorDescription: String? {
            switch self {
            case .unsupportedRequiredField(let name):
                return "工具需要尚未支持的参数 \(name)"
            }
        }
    }

    static func make(
        for definition: CorosToolDefinition,
        now: Date = Date(),
        calendar: Calendar = .current
    ) throws -> [String: CorosValue] {
        guard case .object(let schema) = definition.inputSchema,
              case .object(let properties)? = schema["properties"]
        else {
            return [:]
        }

        let required: Set<String>
        if case .array(let values)? = schema["required"] {
            required = Set(values.compactMap { value in
                guard case .string(let string) = value else { return nil }
                return string
            })
        } else {
            required = []
        }

        let rangeDays = definition.name == "querySportRecords" ? 28 : 7
        let start = calendar.date(byAdding: .day, value: -rangeDays, to: now) ?? now
        var arguments: [String: CorosValue] = [:]

        for (name, property) in properties {
            if let value = inferredValue(
                for: name,
                schema: property,
                start: start,
                end: now,
                rangeDays: rangeDays
            ) {
                arguments[name] = value
            } else if required.contains(name) {
                guard let fallback = requiredFallback(for: name, schema: property) else {
                    throw ArgumentError.unsupportedRequiredField(name)
                }
                arguments[name] = fallback
            }
        }

        if let missing = required.first(where: { properties[$0] == nil }) {
            throw ArgumentError.unsupportedRequiredField(missing)
        }

        return arguments
    }

    private static func inferredValue(
        for name: String,
        schema: CorosValue,
        start: Date,
        end: Date,
        rangeDays: Int
    ) -> CorosValue? {
        guard case .object(let property) = schema else { return nil }
        if let defaultValue = property["default"] {
            return defaultValue
        }

        let normalized = name.lowercased().filter(\.isLetter)
        let description: String
        if case .string(let value)? = property["description"] {
            description = value.lowercased()
        } else {
            description = ""
        }
        let types = declaredTypes(in: property)
        let type = types.first(where: { $0 != "null" }) ?? "string"

        if normalized == "days" {
            if type == "array" {
                return .array(dayStrings(from: start, through: end).map(CorosValue.string))
            }
            return .int(rangeDays)
        }

        if normalized.contains("start")
            && (normalized.contains("date") || normalized.contains("time") || normalized.contains("day"))
        {
            return dateValue(start, type: type, description: description, includesTime: normalized.contains("time"))
        }
        if normalized.contains("end")
            && (normalized.contains("date") || normalized.contains("time") || normalized.contains("day"))
        {
            return dateValue(end, type: type, description: description, includesTime: normalized.contains("time"))
        }
        if normalized == "date" || normalized.hasSuffix("date") || normalized == "day" {
            return dateValue(end, type: type, description: description, includesTime: false)
        }
        if normalized == "page" || normalized == "pagenumber" {
            return .int(1)
        }
        if normalized == "pagesize" || normalized == "limit" {
            return .int(50)
        }

        return nil
    }

    private static func requiredFallback(for name: String, schema: CorosValue) -> CorosValue? {
        guard case .object(let property) = schema else { return nil }
        if allowsNull(property) { return .null }

        let normalized = name.lowercased().filter(\.isLetter)
        let types = declaredTypes(in: property)
        if types.contains("array") { return .array([]) }
        if types.contains("boolean") { return .bool(false) }
        if types.contains("integer") || types.contains("number") {
            if normalized.hasPrefix("max") { return .int(100_000) }
            return .int(0)
        }
        if types.contains("string") { return .string("") }
        if types.contains("object") { return .object([:]) }
        return nil
    }

    private static func declaredTypes(in property: [String: CorosValue]) -> [String] {
        var types: [String] = []
        if case .string(let type)? = property["type"] {
            types.append(type)
        } else if case .array(let values)? = property["type"] {
            types.append(contentsOf: values.compactMap { value in
                guard case .string(let type) = value else { return nil }
                return type
            })
        }
        for compositionKey in ["anyOf", "oneOf"] {
            guard case .array(let variants)? = property[compositionKey] else { continue }
            for variant in variants {
                guard case .object(let variantSchema) = variant else { continue }
                types.append(contentsOf: declaredTypes(in: variantSchema))
            }
        }
        return Array(Set(types)).sorted()
    }

    private static func allowsNull(_ property: [String: CorosValue]) -> Bool {
        declaredTypes(in: property).contains("null")
    }

    private static func dayStrings(from start: Date, through end: Date) -> [String] {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        var result: [String] = []
        var day = Calendar.current.startOfDay(for: start)
        let finalDay = Calendar.current.startOfDay(for: end)
        while day <= finalDay {
            result.append(formatter.string(from: day))
            guard let next = Calendar.current.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }

    private static func dateValue(
        _ date: Date,
        type: String,
        description: String,
        includesTime: Bool
    ) -> CorosValue {
        if type == "integer" || type == "number" {
            let seconds = date.timeIntervalSince1970
            if description.contains("millisecond") || description.contains("毫秒") {
                return .int(Int(seconds * 1_000))
            }
            return .int(Int(seconds))
        }

        if includesTime || description.contains("iso 8601") || description.contains("iso8601") {
            return .string(ISO8601DateFormatter().string(from: date))
        }

        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = description.contains("yyyymmdd") ? "yyyyMMdd" : "yyyy-MM-dd"
        return .string(formatter.string(from: date))
    }
}
