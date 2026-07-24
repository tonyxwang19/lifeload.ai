import Foundation

struct CorosGatewayResolver: Sendable {
    struct Response: Sendable {
        let data: Data
        let statusCode: Int
    }

    enum ResolverError: Error, LocalizedError, Equatable {
        case invalidGatewayURL
        case unsuccessfulMetadataResponse(Int)
        case invalidMetadata
        case untrustedIssuer(String)

        var errorDescription: String? {
            switch self {
            case .invalidGatewayURL:
                return "COROS 全球网关地址无效。"
            case .unsuccessfulMetadataResponse(let statusCode):
                return "COROS 区域发现失败（HTTP \(statusCode)）。"
            case .invalidMetadata:
                return "COROS 区域发现返回了无效 metadata。"
            case .untrustedIssuer(let issuer):
                return "COROS 区域发现返回了不受信任的 issuer：\(issuer)"
            }
        }
    }

    typealias Loader = @Sendable (URL) async throws -> Response

    private static let gatewayHost = "mcp.coros.com"
    private static let trustedRegionalHosts: Set<String> = [
        "mcpcn.coros.com",
        "mcpeu.coros.com",
        "mcpus.coros.com"
    ]

    private let loader: Loader

    init(session: URLSession = .shared) {
        loader = { url in
            let (data, response) = try await session.data(from: url)
            return Response(
                data: data,
                statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0
            )
        }
    }

    init(loader: @escaping Loader) {
        self.loader = loader
    }

    func resolve(_ endpoint: URL) async throws -> URL {
        guard endpoint.host?.lowercased() == Self.gatewayHost else {
            return endpoint
        }
        guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            throw ResolverError.invalidGatewayURL
        }
        components.path = "/.well-known/openid-configuration"
        components.query = nil
        components.fragment = nil
        guard let metadataURL = components.url else {
            throw ResolverError.invalidGatewayURL
        }

        let response = try await loader(metadataURL)
        guard (200..<300).contains(response.statusCode) else {
            throw ResolverError.unsuccessfulMetadataResponse(response.statusCode)
        }
        return try Self.regionalMCPEndpoint(
            from: response.data,
            gatewayEndpoint: endpoint
        )
    }

    static func regionalMCPEndpoint(
        from metadata: Data,
        gatewayEndpoint: URL
    ) throws -> URL {
        struct OpenIDMetadata: Decodable {
            let issuer: String
        }

        guard let decoded = try? JSONDecoder().decode(OpenIDMetadata.self, from: metadata),
              var issuer = URLComponents(string: decoded.issuer),
              issuer.scheme?.lowercased() == "https",
              let host = issuer.host?.lowercased()
        else {
            throw ResolverError.invalidMetadata
        }
        guard trustedRegionalHosts.contains(host) else {
            throw ResolverError.untrustedIssuer(decoded.issuer)
        }

        issuer.path = "/mcp"
        issuer.query = nil
        issuer.fragment = nil
        guard let endpoint = issuer.url else {
            throw ResolverError.invalidMetadata
        }
        return endpoint
    }
}
