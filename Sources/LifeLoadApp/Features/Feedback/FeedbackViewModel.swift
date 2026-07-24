import Foundation
import LifeLoadCore
import AppKit

@MainActor
final class FeedbackViewModel: ObservableObject {
    struct SavedTile: Identifiable, Equatable {
        let id: String
        let title: String
        let savedAt: Date
    }

    @Published private(set) var pending: [FeedbackRequest] = []
    @Published private(set) var records: [FeedbackRecord] = []
    @Published private(set) var morningCheckIns: [MorningCheckIn] = []
    @Published private(set) var categoryOverrides: [String: EventCategory] = [:]
    @Published private(set) var eventFlexibility: [String: EventFlexibility] = [:]
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var recentlySaved: [SavedTile] = []

    private let repository: FeedbackRepository
    var onNewRequests: (([FeedbackRequest]) -> Void)?

    init(repository: FeedbackRepository) {
        self.repository = repository
    }

    func load() {
        Task { await perform { try await self.repository.snapshot() } }
    }

    func reconcile(events: [CalendarEventSnapshot], now: Date = Date()) {
        Task {
            isLoading = true
            defer { isLoading = false }
            do {
                let existingIDs = Set(pending.map(\.id))
                let state = try await repository.reconcileEndedEvents(events, now: now)
                apply(state)
                let newRequests = state.pendingFeedback.filter { !existingIDs.contains($0.id) }
                if !newRequests.isEmpty {
                    onNewRequests?(newRequests)
                }
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func submit(
        request: FeedbackRequest,
        completionStatus: EventCompletionStatus,
        loadKind: LoadKind,
        rpe: Int
    ) {
        Task {
            await perform {
                try await self.repository.submit(
                    requestID: request.id,
                    completionStatus: completionStatus,
                    loadKind: loadKind,
                    rpe: rpe
                )
            }
        }
    }

    func submitDualLoad(
        request: FeedbackRequest,
        physicalRPE: Int,
        mentalRPE: Int
    ) {
        Task {
            isLoading = true
            defer { isLoading = false }
            do {
                let state = try await repository.submitDualLoad(
                    requestID: request.id,
                    physicalRPE: physicalRPE,
                    mentalRPE: mentalRPE
                )
                if !recentlySaved.contains(where: { $0.id == request.id }) {
                    recentlySaved.insert(
                        SavedTile(id: request.id, title: request.eventTitle, savedAt: Date()),
                        at: 0
                    )
                }
                apply(state)
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func skip(_ request: FeedbackRequest) {
        Task {
            await perform { try await self.repository.skip(requestID: request.id) }
        }
    }

    func updateCategory(eventID: String, category: EventCategory) {
        Task {
            await perform {
                try await self.repository.updateCategory(eventID: eventID, category: category)
            }
        }
    }

    func updateFlexibility(eventID: String, flexibility: EventFlexibility) {
        Task {
            await perform {
                try await self.repository.updateFlexibility(
                    eventID: eventID,
                    flexibility: flexibility
                )
            }
        }
    }

    func saveMorningCheckIn(energy: Int, stress: Int, soreness: Int, sleepQuality: Int) {
        Task {
            await perform {
                try await self.repository.saveMorningCheckIn(
                    energy: energy,
                    stress: stress,
                    soreness: soreness,
                    sleepQuality: sleepQuality
                )
            }
        }
    }

    func clearAllData() {
        Task { await perform { try await self.repository.clearAll() } }
    }

    func exportData() {
        Task {
            do {
                let data = try await repository.exportData()
                let state = try JSONSerialization.jsonObject(with: data)
                let preferenceKeys = [
                    "pauseProactivePrompts", "privacyMode", "runningGoal", "workGoal",
                    "planningStyle", "trainingExperience", "trainingLeadHours", "wakeHour",
                    "sleepHour", "preferredTrainingHour", "minimumSleepHours", "runningGoalDate",
                    "agentProvider", "agentModel", "agentBaseURL", "agentGoal"
                ]
                let preferences = Dictionary(uniqueKeysWithValues: preferenceKeys.compactMap { key in
                    UserDefaults.standard.object(forKey: key).map { (key, $0) }
                })
                let export = try JSONSerialization.data(
                    withJSONObject: ["state": state, "preferences": preferences],
                    options: [.prettyPrinted, .sortedKeys]
                )
                let panel = NSSavePanel()
                panel.nameFieldStringValue = "LifeLoad-export.json"
                guard panel.runModal() == .OK, let url = panel.url else { return }
                try export.write(to: url, options: .atomic)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func perform(_ operation: @escaping () async throws -> AppState) async {
        isLoading = true
        defer { isLoading = false }
        do {
            apply(try await operation())
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func apply(_ state: AppState) {
        pending = state.pendingFeedback
        records = state.feedback
        morningCheckIns = state.morningCheckIns
        categoryOverrides = state.categoryOverrides
        eventFlexibility = state.eventFlexibility
    }

    func category(for event: CalendarEventSnapshot) -> EventCategory {
        categoryOverrides[event.id] ?? EventCategory.inferred(from: event)
    }

    func flexibility(for event: CalendarEventSnapshot) -> EventFlexibility {
        eventFlexibility[event.id] ?? .fixed
    }
}
