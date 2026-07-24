import Foundation
import LifeLoadCore
import OSLog

@MainActor
final class CorosConnectionViewModel: ObservableObject {
    enum State: Equatable {
        case disconnected
        case connecting
        case refreshing
        case connected(toolCount: Int)
        case failed(String)

        var label: String {
            switch self {
            case .disconnected: return "未连接"
            case .connecting: return "等待 COROS 授权…"
            case .refreshing: return "正在刷新…"
            case .connected: return "已连接"
            case .failed: return "连接异常"
            }
        }

        var isBusy: Bool {
            self == .connecting || self == .refreshing
        }
    }

    @Published private(set) var state: State = .disconnected
    @Published private(set) var snapshot: CorosSnapshot?
    @Published private(set) var history: [CorosSnapshot] = []
    @Published private(set) var errorMessage: String?

    private let client: CorosMCPClient
    private let repository: FeedbackRepository?
    private var toolCount = 0
    private let logger = Logger(subsystem: "ai.lifeload.desktop", category: "coros")

    init(client: CorosMCPClient, repository: FeedbackRepository? = nil) {
        self.client = client
        self.repository = repository
    }

    func loadHistory() {
        guard let repository else { return }
        Task {
            do {
                history = try await repository.snapshot().corosSnapshots
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func connectAndRefresh() {
        guard !state.isBusy else { return }
        state = .connecting
        errorMessage = nil

        Task {
            do {
                let info = try await client.connect()
                toolCount = info.toolCount
                logger.info(
                    "COROS tools discovered; total=\(info.toolCount, privacy: .public) supported=\(info.supportedLifeLoadTools.joined(separator: ","), privacy: .public)"
                )
                state = .refreshing
                snapshot = try await client.latestSnapshot()
                try await persistSnapshotIfAvailable()
                state = .connected(toolCount: toolCount)
                logSuccessfulRefresh()
            } catch {
                errorMessage = error.localizedDescription
                state = .failed(error.localizedDescription)
                logger.error("COROS connect/refresh failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func refresh() {
        guard !state.isBusy else { return }
        state = .refreshing
        errorMessage = nil
        Task {
            do {
                snapshot = try await client.latestSnapshot()
                try await persistSnapshotIfAvailable()
                let info = try await client.connect()
                toolCount = info.toolCount
                logger.info(
                    "COROS tools discovered; total=\(info.toolCount, privacy: .public) supported=\(info.supportedLifeLoadTools.joined(separator: ","), privacy: .public)"
                )
                state = .connected(toolCount: toolCount)
                logSuccessfulRefresh()
            } catch {
                errorMessage = error.localizedDescription
                state = .failed(error.localizedDescription)
                logger.error("COROS refresh failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func refreshIfConnected() {
        guard case .connected = state else { return }
        refresh()
    }

    func disconnect() {
        guard !state.isBusy else { return }
        Task {
            await client.disconnect(clearAuthorization: true)
            snapshot = nil
            errorMessage = nil
            toolCount = 0
            state = .disconnected
        }
    }

    func clearDisplayedData() {
        snapshot = nil
        history = []
    }

    private func logSuccessfulRefresh() {
        let recovery = snapshot?.recovery
        let workoutCount = snapshot?.recentWorkouts.count ?? 0
        logger.info(
            "COROS refresh succeeded; tools=\(self.toolCount, privacy: .public) sleep=\(recovery?.sleepMinutes != nil, privacy: .public) hrv=\(recovery?.hrvMilliseconds != nil, privacy: .public) restingHR=\(recovery?.restingHeartRate != nil, privacy: .public) recovery=\(recovery?.recoveryScore != nil, privacy: .public) workouts=\(workoutCount, privacy: .public)"
        )
    }

    private func persistSnapshotIfAvailable() async throws {
        guard let snapshot, let repository else { return }
        let state = try await repository.recordCorosSnapshot(snapshot)
        history = state.corosSnapshots
    }
}
