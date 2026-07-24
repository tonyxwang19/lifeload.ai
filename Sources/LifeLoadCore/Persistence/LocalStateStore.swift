import Foundation

public actor LocalStateStore: AppStateStoring {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            self.fileURL = support
                .appendingPathComponent("LifeLoad", isDirectory: true)
                .appendingPathComponent("state.json")
        }

        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder.dateEncodingStrategy = .secondsSince1970
        self.decoder.dateDecodingStrategy = .secondsSince1970
    }

    public func load() async throws -> AppState {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return AppState()
        }
        return try decoder.decode(AppState.self, from: Data(contentsOf: fileURL))
    }

    public func save(_ state: AppState) async throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try encoder.encode(state).write(to: fileURL, options: .atomic)
    }
}
