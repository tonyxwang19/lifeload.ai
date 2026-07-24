import Foundation
import Security

enum AgentProvider: String, CaseIterable, Identifiable {
    case openai
    case anthropic
    case google

    var id: Self { self }

    var displayName: String {
        switch self {
        case .openai: "OpenAI-compatible"
        case .anthropic: "Anthropic-compatible"
        case .google: "Google-compatible"
        }
    }
}

struct AgentConfiguration {
    let provider: AgentProvider
    let model: String
    let baseURL: String?
    let apiKey: String
    let goal: String

    var isComplete: Bool {
        !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && baseURL != nil
            && !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

@MainActor
final class AgentConfigurationStore: ObservableObject {
    @Published var provider: AgentProvider
    @Published var model: String
    @Published var baseURL: String
    @Published var goal: String
    @Published private(set) var hasAPIKey: Bool
    @Published var errorMessage: String?

    private let defaults: UserDefaults
    private let keychain: AgentAPIKeyStorage

    init(
        defaults: UserDefaults = .standard,
        keychain: AgentAPIKeyStorage = AgentAPIKeyStorage()
    ) {
        self.defaults = defaults
        self.keychain = keychain
        let provider = AgentProvider(
            rawValue: defaults.string(forKey: "agentProvider") ?? ""
        ) ?? .openai
        let baseURL = defaults.string(forKey: "agentBaseURL") ?? ""
        self.provider = provider
        self.model = defaults.string(forKey: "agentModel") ?? ""
        self.baseURL = baseURL
        self.goal = defaults.string(forKey: "agentGoal") ?? ""
        self.hasAPIKey = keychain.load(
            for: provider,
            baseURL: baseURL
        ) != nil
    }

    func save(
        provider: AgentProvider,
        model: String,
        baseURL: String,
        apiKey: String,
        goal: String
    ) {
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBaseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedModel.isEmpty else {
            errorMessage = "必须填写 Model。"
            return
        }
        guard !trimmedBaseURL.isEmpty, Self.isAllowedBaseURL(trimmedBaseURL) else {
            errorMessage = "必须填写 Base URL，并使用 HTTPS；本地开发仅允许 127.0.0.1 或 localhost。"
            return
        }
        self.provider = provider
        self.model = trimmedModel
        self.baseURL = trimmedBaseURL
        self.goal = goal.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.set(provider.rawValue, forKey: "agentProvider")
        defaults.set(self.model, forKey: "agentModel")
        defaults.set(self.baseURL, forKey: "agentBaseURL")
        defaults.set(self.goal, forKey: "agentGoal")

        do {
            if !apiKey.isEmpty {
                try keychain.save(apiKey, for: provider, baseURL: trimmedBaseURL)
            }
            hasAPIKey = keychain.load(for: provider, baseURL: trimmedBaseURL) != nil
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func configuration() -> AgentConfiguration {
        AgentConfiguration(
            provider: provider,
            model: model,
            baseURL: baseURL.isEmpty ? nil : baseURL,
            apiKey: keychain.load(for: provider, baseURL: baseURL) ?? "",
            goal: goal
        )
    }

    func clear() {
        defaults.removeObject(forKey: "agentProvider")
        defaults.removeObject(forKey: "agentModel")
        defaults.removeObject(forKey: "agentBaseURL")
        defaults.removeObject(forKey: "agentGoal")
        keychain.clearAll()
        provider = .openai
        model = ""
        baseURL = ""
        goal = ""
        hasAPIKey = false
    }

    private static func isAllowedBaseURL(_ value: String) -> Bool {
        guard let components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              components.user == nil,
              components.password == nil,
              components.query == nil,
              components.fragment == nil
        else { return false }
        if scheme == "https" { return true }
        return scheme == "http" && (host == "127.0.0.1" || host == "localhost")
    }
}

final class AgentAPIKeyStorage: @unchecked Sendable {
    private let service = "ai.lifeload.agent"
    private let lock = NSLock()

    func save(_ value: String, for provider: AgentProvider, baseURL: String) throws {
        lock.lock()
        defer { lock.unlock() }
        let baseQuery = baseQuery(for: provider, baseURL: baseURL)
        SecItemDelete(baseQuery as CFDictionary)
        var query = baseQuery
        query[kSecValueData as String] = Data(value.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw AgentKeychainError(status: status)
        }
    }

    func load(for provider: AgentProvider, baseURL: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        var query = baseQuery(for: provider, baseURL: baseURL)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func clearAll() {
        lock.lock()
        defer { lock.unlock() }
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service
        ] as CFDictionary)
    }

    private func baseQuery(
        for provider: AgentProvider,
        baseURL: String
    ) -> [String: Any] {
        let endpoint = baseURL.lowercased()
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "\(provider.rawValue)|\(endpoint)"
        ]
    }
}

private struct AgentKeychainError: LocalizedError {
    let status: OSStatus
    var errorDescription: String? { "无法保存 Agent API Key（\(status)）。" }
}
