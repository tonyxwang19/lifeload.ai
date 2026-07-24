import Foundation
import LifeLoadCore

struct AgentScheduleProposal: Codable, Equatable, Identifiable {
    let title: String
    let kind: ManagedEventKind
    let startAt: Date
    let durationMinutes: Int
    let reason: String

    var id: String {
        "\(kind.rawValue)|\(title)|\(startAt.timeIntervalSince1970)"
    }

    var endAt: Date {
        startAt.addingTimeInterval(TimeInterval(durationMinutes * 60))
    }
}

struct AgentReply: Equatable {
    let message: String
    let proposals: [AgentScheduleProposal]
}

struct AgentEventContext: Encodable {
    let eventID: String
    let title: String
    let category: String
    let startedAt: Date
    let endedAt: Date
    let durationMinutes: Int

    init(request: FeedbackRequest) {
        eventID = request.eventID
        title = request.eventTitle
        category = request.category.rawValue
        startedAt = request.startDate
        endedAt = request.endDate
        durationMinutes = request.durationMinutes
    }
}

struct AgentRunContext: Encodable {
    let goal: String
    let runningGoal: String
    let workGoal: String
    let planningStyle: String
    let trigger: String
    let event: AgentEventContext?
}

protocol LifeLoadAgentResponding: Sendable {
    func send(
        conversationID: UUID,
        message: String,
        configuration: AgentConfiguration,
        context: AgentRunContext
    ) async throws -> AgentReply
}

actor LifeLoadAgentClient: LifeLoadAgentResponding {
    private let endpoint: URL
    private let session: URLSession

    init(
        endpoint: URL = URL(string: "http://127.0.0.1:8123/chat")!,
        session: URLSession = .shared
    ) {
        self.endpoint = endpoint
        self.session = session
    }

    func send(
        conversationID: UUID,
        message: String,
        configuration: AgentConfiguration,
        context: AgentRunContext
    ) async throws -> AgentReply {
        let payload = ChatRequest(
            conversationID: conversationID.uuidString,
            provider: configuration.provider.rawValue,
            model: configuration.model,
            baseURL: configuration.baseURL,
            apiKey: configuration.apiKey,
            message: message,
            context: context
        )
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(payload)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AgentClientError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let detail = (try? JSONDecoder().decode(ErrorResponse.self, from: data).detail)
            throw AgentClientError.server(detail ?? "HTTP \(http.statusCode)")
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(ChatResponse.self, from: data)
        return AgentReply(
            message: decoded.response.message,
            proposals: decoded.response.proposals
        )
    }
}

private struct ChatRequest: Encodable {
    let conversationID: String
    let provider: String
    let model: String
    let baseURL: String?
    let apiKey: String
    let message: String
    let context: AgentRunContext
}

private struct ChatResponse: Decodable {
    struct Response: Decodable {
        let message: String
        let proposals: [AgentScheduleProposal]
    }

    let response: Response
}

private struct ErrorResponse: Decodable {
    let detail: String
}

private enum AgentClientError: LocalizedError {
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse: "Agent 服务返回了无效响应。"
        case .server(let detail): "Agent 服务错误：\(detail)"
        }
    }
}
