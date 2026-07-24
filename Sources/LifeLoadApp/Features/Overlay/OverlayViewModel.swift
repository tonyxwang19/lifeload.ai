import Foundation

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
}

@MainActor
final class OverlayViewModel: ObservableObject {
    @Published var isExpanded = false {
        didSet { onExpansionChanged?(isExpanded) }
    }
    @Published var selectedTab: OverlayTab = .chat
    @Published var capacityLabel = "Balanced"
    @Published var chatMessages: [ChatMessage] = []

    var onExpansionChanged: ((Bool) -> Void)?
    var onHideRequested: (() -> Void)?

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
    }
}
