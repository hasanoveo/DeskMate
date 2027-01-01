import AI
import CryptoKit
import Foundation

/// What the model checks found, per model (plan 010, T17), kept in the settings as JSON. A model is
/// known by a fingerprint of its server and name — a SHA-256, so neither is written again here.
/// A model without a result only reads (Q11).
public struct ModelCheckRecords: Codable, Hashable, Sendable {
    /// One model's latest check.
    public struct Record: Codable, Hashable, Sendable {
        public var result: ModelCheckResult
        /// The user let a read-only model make changes anyway (Q12).
        public var writesAllowedAnyway: Bool
    }

    /// Most models remembered; the oldest checks go first.
    static let limit = 10

    private var records: [String: Record]

    public init() {
        records = [:]
    }

    /// The records stored as `json`; none when it is empty or unreadable.
    public init(json: String) {
        records = (try? JSONDecoder().decode([String: Record].self, from: Data(json.utf8))) ?? [:]
    }

    public var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard !records.isEmpty, let data = try? encoder.encode(records) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The model of `configuration`; `nil` when AI is not set up.
    static func fingerprint(_ configuration: AIConfiguration) -> String? {
        guard case .ready(let endpoint, let model) = configuration.state else { return nil }
        let digest = SHA256.hash(data: Data("\(endpoint.baseURL.absoluteString)\n\(model)".utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// The latest check of the configured model.
    public func record(for configuration: AIConfiguration) -> Record? {
        Self.fingerprint(configuration).flatMap { records[$0] }
    }

    /// What the agent may do with the configured model (T14, T16, Q11).
    public func capability(for configuration: AIConfiguration) -> AgentCapability {
        guard let record = record(for: configuration) else { return .readOnly }
        if record.result.capability == .readOnly, record.writesAllowedAnyway { return .full }
        return record.result.capability
    }

    /// Keeps `result` as the configured model's latest check; a new check takes back "allow anyway".
    public mutating func save(_ result: ModelCheckResult, for configuration: AIConfiguration) {
        guard let fingerprint = Self.fingerprint(configuration) else { return }
        records[fingerprint] = Record(result: result, writesAllowedAnyway: false)
        while records.count > Self.limit, let oldest = records.min(by: { $0.value.result.date < $1.value.result.date }) {
            records[oldest.key] = nil
        }
    }

    /// Lets a read-only model make changes anyway, or takes that back. Only for a read-only result.
    public mutating func allowWritesAnyway(_ allowed: Bool, for configuration: AIConfiguration) {
        guard let fingerprint = Self.fingerprint(configuration), var record = records[fingerprint],
              record.result.capability == .readOnly
        else { return }
        record.writesAllowedAnyway = allowed
        records[fingerprint] = record
    }
}
