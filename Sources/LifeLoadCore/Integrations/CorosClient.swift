import Foundation

public struct CorosWorkoutSnapshot: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let startedAt: Date
    public let durationMinutes: Int
    public let averageHeartRate: Int?
    public let sportName: String?

    public init(
        id: String,
        startedAt: Date,
        durationMinutes: Int,
        averageHeartRate: Int? = nil,
        sportName: String? = nil
    ) {
        self.id = id
        self.startedAt = startedAt
        self.durationMinutes = durationMinutes
        self.averageHeartRate = averageHeartRate
        self.sportName = sportName
    }
}

public struct CorosSnapshot: Codable, Equatable, Sendable {
    public let capturedAt: Date
    public let recovery: RecoverySnapshot?
    public let recentWorkouts: [CorosWorkoutSnapshot]

    public init(
        capturedAt: Date = Date(),
        recovery: RecoverySnapshot? = nil,
        recentWorkouts: [CorosWorkoutSnapshot] = []
    ) {
        self.capturedAt = capturedAt
        self.recovery = recovery
        self.recentWorkouts = recentWorkouts
    }
}

public protocol CorosClient: Sendable {
    func latestSnapshot() async throws -> CorosSnapshot
}

public enum CorosValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([CorosValue])
    case object([String: CorosValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([CorosValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: CorosValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let value):
            try container.encode(value)
        case .int(let value):
            try container.encode(value)
        case .double(let value):
            try container.encode(value)
        case .string(let value):
            try container.encode(value)
        case .array(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        }
    }
}

public struct CorosToolDefinition: Equatable, Sendable {
    public let name: String
    public let inputSchema: CorosValue

    public init(name: String, inputSchema: CorosValue) {
        self.name = name
        self.inputSchema = inputSchema
    }
}

public struct CorosToolResult: Equatable, Sendable {
    public let textBlocks: [String]

    public init(textBlocks: [String]) {
        self.textBlocks = textBlocks
    }
}

public protocol CorosMCPTransport: Sendable {
    func connect() async throws
    func disconnect() async
    func clearAuthorization() async
    func listTools() async throws -> [CorosToolDefinition]
    func callTool(name: String, arguments: [String: CorosValue]) async throws -> CorosToolResult
}

public struct CorosConnectionInfo: Equatable, Sendable {
    public let toolCount: Int
    public let supportedLifeLoadTools: [String]

    public init(toolCount: Int, supportedLifeLoadTools: [String]) {
        self.toolCount = toolCount
        self.supportedLifeLoadTools = supportedLifeLoadTools
    }
}

public struct MockCorosClient: CorosClient {
    private let snapshot: CorosSnapshot

    public init(snapshot: CorosSnapshot = CorosSnapshot()) {
        self.snapshot = snapshot
    }

    public func latestSnapshot() async throws -> CorosSnapshot {
        snapshot
    }
}

public struct CorosMCPClient: CorosClient {
    public enum ClientError: Error, LocalizedError, Equatable {
        case noSupportedTools
        case noReadableData([String])

        public var errorDescription: String? {
            switch self {
            case .noSupportedTools:
                return "COROS 已连接，但没有发现 LifeLoad 所需的只读工具。"
            case .noReadableData(let messages):
                return "COROS 已连接，但暂时无法读取数据：\(messages.joined(separator: "；"))"
            }
        }
    }

    private static let requestedTools = [
        "queryDailyHealthData",
        "querySleepData",
        "querySleepHrv",
        "queryRestingHeartRate",
        "queryRecoveryStatus",
        "querySportRecords"
    ]

    private let transport: any CorosMCPTransport

    public init(transport: any CorosMCPTransport) {
        self.transport = transport
    }

    public func connect() async throws -> CorosConnectionInfo {
        try await transport.connect()
        let tools = try await transport.listTools()
        let names = Set(tools.map(\.name))
        let supported = Self.requestedTools.filter(names.contains)
        guard !supported.isEmpty else {
            throw ClientError.noSupportedTools
        }
        return CorosConnectionInfo(toolCount: tools.count, supportedLifeLoadTools: supported)
    }

    public func disconnect(clearAuthorization: Bool = false) async {
        await transport.disconnect()
        if clearAuthorization {
            await transport.clearAuthorization()
        }
    }

    public func latestSnapshot() async throws -> CorosSnapshot {
        try await transport.connect()
        let definitions = try await transport.listTools()
        let definitionsByName = Dictionary(uniqueKeysWithValues: definitions.map { ($0.name, $0) })

        var payloads: [String: [String]] = [:]
        var failures: [String] = []

        for name in Self.requestedTools {
            guard let definition = definitionsByName[name] else { continue }
            do {
                let arguments = try CorosToolArguments.make(for: definition)
                let result = try await transport.callTool(name: name, arguments: arguments)
                payloads[name] = result.textBlocks
            } catch {
                failures.append("\(name): \(error.localizedDescription)")
            }
        }

        guard !payloads.isEmpty else {
            if definitionsByName.keys.allSatisfy({ !Self.requestedTools.contains($0) }) {
                throw ClientError.noSupportedTools
            }
            throw ClientError.noReadableData(failures)
        }

        return CorosSnapshotMapper().makeSnapshot(from: payloads)
    }
}
