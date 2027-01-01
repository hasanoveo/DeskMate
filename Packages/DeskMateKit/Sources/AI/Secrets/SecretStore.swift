import Foundation
import Synchronization

/// Where secrets (API keys) live. The app's store is the Keychain; nothing else may hold a key on disk.
public protocol SecretStore: Sendable {
    /// Whether a secret is stored, without reading it — never asks the user for anything.
    func hasSecret(for account: String) -> Bool
    /// The stored secret. With the Keychain, macOS may ask the user to allow this.
    func secret(for account: String) throws -> String?
    func setSecret(_ secret: String, for account: String) throws
    func removeSecret(for account: String) throws
}

public enum SecretStoreError: Error, Equatable, Sendable {
    /// The user did not allow the secret to be read.
    case denied
    /// The Keychain answered with an error code.
    case keychain(status: Int32)
}

/// A key belongs to the address it was saved for: it is never offered to another server.
public extension SecretStore {
    func hasKey(for endpoint: AIEndpoint) -> Bool {
        hasSecret(for: endpoint.identity)
    }

    func key(for endpoint: AIEndpoint) throws -> String? {
        try secret(for: endpoint.identity)
    }

    func setKey(_ key: String, for endpoint: AIEndpoint) throws {
        try setSecret(key, for: endpoint.identity)
    }

    func removeKey(for endpoint: AIEndpoint) throws {
        try removeSecret(for: endpoint.identity)
    }
}

/// Secrets in memory only — for tests.
public final class InMemorySecretStore: SecretStore {
    private let secrets = Mutex<[String: String]>([:])

    public init() {}

    public func hasSecret(for account: String) -> Bool {
        secrets.withLock { $0[account] != nil }
    }

    public func secret(for account: String) throws -> String? {
        secrets.withLock { $0[account] }
    }

    public func setSecret(_ secret: String, for account: String) throws {
        secrets.withLock { $0[account] = secret }
    }

    public func removeSecret(for account: String) throws {
        secrets.withLock { $0[account] = nil }
    }
}

/// Reads each secret from the store behind it once and keeps it in memory for the life of the app,
/// so the Keychain (and any permission it asks for) is not consulted on every request.
public final class CachingSecretStore: SecretStore {
    private let store: any SecretStore
    private let cache = Mutex<[String: String]>([:])

    public init(_ store: any SecretStore) {
        self.store = store
    }

    public func hasSecret(for account: String) -> Bool {
        cache.withLock { $0[account] != nil } || store.hasSecret(for: account)
    }

    public func secret(for account: String) throws -> String? {
        if let cached = cache.withLock({ $0[account] }) { return cached }
        let secret = try store.secret(for: account)
        if let secret { cache.withLock { $0[account] = secret } }
        return secret
    }

    public func setSecret(_ secret: String, for account: String) throws {
        try store.setSecret(secret, for: account)
        cache.withLock { $0[account] = secret }
    }

    public func removeSecret(for account: String) throws {
        cache.withLock { $0[account] = nil }
        try store.removeSecret(for: account)
    }
}
