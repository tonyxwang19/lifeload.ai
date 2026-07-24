import AppKit
import Foundation
import LifeLoadCore
import MCP
import Network
import Security

actor CorosMCPRemoteTransport: CorosMCPTransport {
    static let gatewayEndpoint = URL(string: "https://mcp.coros.com/mcp")!

    private let endpoint: URL
    private let gatewayResolver: CorosGatewayResolver
    private let tokenStorage: CorosKeychainTokenStorage
    private let authorizationDelegate: CorosOAuthLoopbackDelegate
    private var client: Client?

    init(
        endpoint: URL = gatewayEndpoint,
        gatewayResolver: CorosGatewayResolver = CorosGatewayResolver(),
        tokenStorage: CorosKeychainTokenStorage = CorosKeychainTokenStorage(),
        authorizationDelegate: CorosOAuthLoopbackDelegate = CorosOAuthLoopbackDelegate()
    ) {
        self.endpoint = endpoint
        self.gatewayResolver = gatewayResolver
        self.tokenStorage = tokenStorage
        self.authorizationDelegate = authorizationDelegate
    }

    func connect() async throws {
        guard client == nil else { return }

        let regionalEndpoint = try await gatewayResolver.resolve(endpoint)
        let restoredClientID = tokenStorage.load()?.clientID ?? ""
        let configuration = OAuthConfiguration(
            grantType: .authorizationCode,
            authentication: .none(clientID: restoredClientID),
            authorizationRedirectURI: authorizationDelegate.redirectURI,
            clientName: "LifeLoad AI",
            authorizationDelegate: authorizationDelegate
        )
        let authorizer = OAuthAuthorizer(
            configuration: configuration,
            tokenStorage: tokenStorage
        )
        let transport = HTTPClientTransport(
            endpoint: regionalEndpoint,
            streaming: false,
            authorizer: authorizer
        )
        let newClient = Client(
            name: "LifeLoad AI",
            version: "0.1.0",
            title: "LifeLoad AI"
        )

        do {
            try await newClient.connect(transport: transport)
            client = newClient
        } catch {
            await newClient.disconnect()
            throw error
        }
    }

    func disconnect() async {
        guard let client else { return }
        self.client = nil
        await client.disconnect()
    }

    func clearAuthorization() async {
        tokenStorage.clear()
    }

    func listTools() async throws -> [CorosToolDefinition] {
        guard let client else { throw CorosTransportError.notConnected }
        let (tools, _) = try await client.listTools()
        return try tools.map { tool in
            CorosToolDefinition(
                name: tool.name,
                inputSchema: try Self.corosValue(from: tool.inputSchema)
            )
        }
    }

    func callTool(
        name: String,
        arguments: [String: CorosValue]
    ) async throws -> CorosToolResult {
        guard let client else { throw CorosTransportError.notConnected }
        let mcpArguments = try arguments.mapValues(Self.mcpValue)
        let (content, isError) = try await client.callTool(name: name, arguments: mcpArguments)
        let textBlocks = content.compactMap { item -> String? in
            if case .text(let text, _, _) = item { return text }
            return nil
        }
        if isError == true {
            throw CorosTransportError.toolCallFailed(
                name: name,
                message: textBlocks.joined(separator: "\n")
            )
        }
        return CorosToolResult(textBlocks: textBlocks)
    }

    private static func mcpValue(from value: CorosValue) throws -> MCP.Value {
        let data = try JSONEncoder().encode(value)
        return try JSONDecoder().decode(MCP.Value.self, from: data)
    }

    private static func corosValue(from value: MCP.Value) throws -> CorosValue {
        let data = try JSONEncoder().encode(value)
        return try JSONDecoder().decode(CorosValue.self, from: data)
    }

}

private enum CorosTransportError: Error, LocalizedError {
    case notConnected
    case toolCallFailed(name: String, message: String)

    var errorDescription: String? {
        switch self {
        case .notConnected:
            return "COROS MCP 尚未连接。"
        case .toolCallFailed(let name, let message):
            return message.isEmpty ? "COROS 工具 \(name) 调用失败。" : message
        }
    }
}

final class CorosKeychainTokenStorage: TokenStorage, @unchecked Sendable {
    private let service = "ai.lifeload.coros.oauth"
    private let account = "gateway"
    private let lock = NSLock()

    func save(_ token: OAuthAccessToken) {
        guard let data = try? JSONEncoder().encode(token) else { return }
        lock.lock()
        defer { lock.unlock() }

        SecItemDelete(baseQuery as CFDictionary)
        var query = baseQuery
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }

    func load() -> OAuthAccessToken? {
        lock.lock()
        defer { lock.unlock() }

        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        let token = try? JSONDecoder().decode(OAuthAccessToken.self, from: data)
        return token
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        SecItemDelete(baseQuery as CFDictionary)
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

final class CorosOAuthLoopbackDelegate: OAuthAuthorizationDelegate, @unchecked Sendable {
    enum CallbackError: Error, LocalizedError {
        case listenerFailed(String)
        case browserCouldNotOpen
        case invalidCallback
        case timedOut

        var errorDescription: String? {
            switch self {
            case .listenerFailed(let message): return "无法启动 COROS 登录回调：\(message)"
            case .browserCouldNotOpen: return "无法打开 COROS 登录页面。"
            case .invalidCallback: return "COROS 登录回调无效，请重试。"
            case .timedOut: return "COROS 登录等待超时，请重试。"
            }
        }
    }

    let redirectURI: URL
    private let port: NWEndpoint.Port

    init(port: UInt16 = 43_123) {
        self.port = NWEndpoint.Port(rawValue: port)!
        redirectURI = URL(string: "http://127.0.0.1:\(port)/callback")!
    }

    func presentAuthorizationURL(_ url: URL) async throws -> URL {
        let listener = try NWListener(using: .tcp, on: port)
        let (stream, continuation) = AsyncThrowingStream<URL, Error>.makeStream()

        listener.stateUpdateHandler = { state in
            switch state {
            case .ready:
                Task { @MainActor in
                    guard NSWorkspace.shared.open(url) else {
                        continuation.finish(throwing: CallbackError.browserCouldNotOpen)
                        return
                    }
                }
            case .failed(let error):
                continuation.finish(throwing: CallbackError.listenerFailed(error.localizedDescription))
            default:
                break
            }
        }
        listener.newConnectionHandler = { [redirectURI] connection in
            Self.receiveCallback(
                on: connection,
                redirectURI: redirectURI,
                continuation: continuation
            )
        }
        listener.start(queue: DispatchQueue(label: "ai.lifeload.coros-oauth-loopback"))
        defer { listener.cancel() }

        return try await withThrowingTaskGroup(of: URL.self) { group in
            group.addTask {
                for try await callbackURL in stream {
                    return callbackURL
                }
                throw CallbackError.invalidCallback
            }
            group.addTask {
                try await Task.sleep(for: .seconds(300))
                throw CallbackError.timedOut
            }

            guard let result = try await group.next() else {
                throw CallbackError.invalidCallback
            }
            group.cancelAll()
            continuation.finish()
            return result
        }
    }

    private static func receiveCallback(
        on connection: NWConnection,
        redirectURI: URL,
        continuation: AsyncThrowingStream<URL, Error>.Continuation
    ) {
        connection.start(queue: DispatchQueue(label: "ai.lifeload.coros-oauth-connection"))
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { data, _, _, error in
            guard error == nil,
                  let data,
                  let request = String(data: data, encoding: .utf8),
                  let requestTarget = request.split(separator: "\r\n").first?.split(separator: " ").dropFirst().first,
                  let callbackURL = URL(string: String(requestTarget), relativeTo: redirectURI)?.absoluteURL,
                  callbackURL.path == redirectURI.path
            else {
                continuation.finish(throwing: CallbackError.invalidCallback)
                connection.cancel()
                return
            }

            let body = """
            <!doctype html><meta charset="utf-8"><title>LifeLoad</title>
            <style>body{font:16px -apple-system;padding:48px;color:#17201f}main{max-width:520px;margin:auto}</style>
            <main><h2>COROS 已连接到 LifeLoad</h2><p>现在可以关闭这个页面，回到 LifeLoad。</p></main>
            """
            let response = """
            HTTP/1.1 200 OK\r
            Content-Type: text/html; charset=utf-8\r
            Content-Length: \(body.utf8.count)\r
            Connection: close\r
            \r
            \(body)
            """
            connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in
                connection.cancel()
            })
            continuation.yield(callbackURL)
            continuation.finish()
        }
    }
}
