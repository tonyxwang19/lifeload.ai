import Foundation
import LifeLoadCore

enum OverlayTab: String, CaseIterable, Identifiable {
    case chat = "Chat"
    case calendar = "Calendar"
    case feedback = "Feedback"
    case insights = "Insights"

    var id: Self { self }

    var symbolName: String {
        switch self {
        case .chat: "bubble.left.and.bubble.right"
        case .calendar: "calendar"
        case .feedback: "checkmark.bubble"
        case .insights: "chart.xyaxis.line"
        }
    }
}

struct ChatMessage: Identifiable, Equatable {
    enum Author {
        case user
        case agent
    }

    let id = UUID()
    let author: Author
    let text: String
    let proposals: [AgentScheduleProposal]

    init(author: Author, text: String, proposals: [AgentScheduleProposal] = []) {
        self.author = author
        self.text = text
        self.proposals = proposals
    }
}

@MainActor
final class OverlayViewModel: ObservableObject {
    @Published var isExpanded = false {
        didSet { onExpansionChanged?(isExpanded) }
    }
    @Published var selectedTab: OverlayTab = .chat
    @Published var capacityLabel = "Balanced"
    @Published var chatMessages: [ChatMessage] = []
    @Published private(set) var isAgentResponding = false
    @Published var agentErrorMessage: String?
    @Published private(set) var acceptedProposalIDs: Set<String> = []

    var onExpansionChanged: ((Bool) -> Void)?
    var onHideRequested: (() -> Void)?
    var onProposalAccepted: ((AgentScheduleProposal) -> Bool)?

    let agentConfiguration: AgentConfigurationStore
    private let agentClient: any LifeLoadAgentResponding
    private let conversationID = UUID()
    private var handledEventIDs: Set<String> = []

    init(
        agentClient: any LifeLoadAgentResponding = LifeLoadAgentClient(),
        agentConfiguration: AgentConfigurationStore = AgentConfigurationStore()
    ) {
        self.agentClient = agentClient
        self.agentConfiguration = agentConfiguration
    }

    func toggleExpansion() {
        isExpanded.toggle()
    }

    func hide() {
        onHideRequested?()
    }

    func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        chatMessages.append(ChatMessage(author: .user, text: trimmed))
        runAgent(message: trimmed, trigger: "user", event: nil)
    }

    func handleEndedEvent(_ request: FeedbackRequest) {
        guard !handledEventIDs.contains(request.eventID) else { return }
        handledEventIDs.insert(request.eventID)
        let fallback = proactivePrompt(for: request)
        selectedTab = .chat
        if !isExpanded {
            toggleExpansion()
        }

        guard agentConfiguration.configuration().isComplete else {
            chatMessages.append(ChatMessage(author: .agent, text: fallback))
            agentErrorMessage = "请在设置中配置 Agent provider、model 和 API Key，以启用智能安排。"
            return
        }
        runAgent(message: fallback, trigger: "event_ended", event: request)
    }

    func accept(_ proposal: AgentScheduleProposal) {
        guard !acceptedProposalIDs.contains(proposal.id) else { return }
        if onProposalAccepted?(proposal) == true {
            acceptedProposalIDs.insert(proposal.id)
            chatMessages.append(
                ChatMessage(author: .agent, text: "已添加「\(proposal.title)」到 LifeLoad 日历。")
            )
        } else {
            agentErrorMessage = "无法添加日历事件，请检查 Calendar 权限后重试。"
        }
    }

    private func runAgent(
        message: String,
        trigger: String,
        event: FeedbackRequest?
    ) {
        let configuration = agentConfiguration.configuration()
        guard configuration.isComplete else {
            agentErrorMessage = "请先在设置中配置 Agent provider、model 和 API Key。"
            return
        }
        let defaults = UserDefaults.standard
        let context = AgentRunContext(
            goal: configuration.goal,
            runningGoal: defaults.string(forKey: "runningGoal") ?? "",
            workGoal: defaults.string(forKey: "workGoal") ?? "",
            planningStyle: defaults.string(forKey: "planningStyle") ?? "balanced",
            trigger: trigger,
            event: event.map(AgentEventContext.init)
        )
        isAgentResponding = true
        agentErrorMessage = nil
        Task {
            defer { isAgentResponding = false }
            do {
                let reply = try await agentClient.send(
                    conversationID: conversationID,
                    message: message,
                    configuration: configuration,
                    context: context
                )
                chatMessages.append(
                    ChatMessage(
                        author: .agent,
                        text: reply.message,
                        proposals: reply.proposals
                    )
                )
            } catch {
                agentErrorMessage = error.localizedDescription
                if let event {
                    chatMessages.append(
                        ChatMessage(author: .agent, text: proactivePrompt(for: event))
                    )
                }
            }
        }
    }

    private func proactivePrompt(for request: FeedbackRequest) -> String {
        switch request.category {
        case .training:
            "刚完成「\(request.eventTitle)」。感觉怎么样？是否完成，以及身体和心理 RPE 分别是多少？"
        default:
            "「\(request.eventTitle)」刚结束。完成得怎么样？需要我根据接下来的日程安排训练、恢复或其他工作吗？"
        }
    }
}
