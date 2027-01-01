import Foundation
import Synchronization
import Testing
@testable import AI

/// Counts how often the secrets behind it are read.
final class CountingSecretStore: SecretStore {
    let inner = InMemorySecretStore()
    private let count = Mutex(0)
    private let failure = Mutex<SecretStoreError?>(nil)

    var reads: Int { count.withLock { $0 } }

    func failReads(with error: SecretStoreError?) {
        failure.withLock { $0 = error }
    }

    func hasSecret(for account: String) -> Bool { inner.hasSecret(for: account) }

    func secret(for account: String) throws -> String? {
        count.withLock { $0 += 1 }
        if let error = failure.withLock({ $0 }) { throw error }
        return try inner.secret(for: account)
    }

    func setSecret(_ secret: String, for account: String) throws { try inner.setSecret(secret, for: account) }
    func removeSecret(for account: String) throws { try inner.removeSecret(for: account) }
}

@Suite struct SecretStoreTests {
    let home = try! AIEndpoint(address: "http://localhost:11434")
    let office = try! AIEndpoint(address: "https://server.example")

    @Test func writeReadReplaceRemove() throws {
        let store = InMemorySecretStore()
        #expect(!store.hasKey(for: office))
        #expect(try store.key(for: office) == nil)

        try store.setKey("invented-key-1", for: office)
        #expect(store.hasKey(for: office))
        #expect(try store.key(for: office) == "invented-key-1")

        try store.setKey("invented-key-2", for: office)
        #expect(try store.key(for: office) == "invented-key-2")

        try store.removeKey(for: office)
        #expect(!store.hasKey(for: office))
        #expect(try store.key(for: office) == nil)
        // Removing what is not there is not an error.
        try store.removeKey(for: office)
    }

    @Test func aKeyBelongsToItsAddress() throws {
        let store = InMemorySecretStore()
        try store.setKey("invented-office-key", for: office)

        // The address changed: the new server has no key and is not offered the old one.
        #expect(!store.hasKey(for: home))
        #expect(try store.key(for: home) == nil)

        // The address is back: so is its key.
        #expect(store.hasKey(for: office))
        #expect(try store.key(for: office) == "invented-office-key")

        // The same server written differently is the same server.
        let sameOffice = try AIEndpoint(address: "HTTPS://Server.Example/v1/")
        #expect(try store.key(for: sameOffice) == "invented-office-key")

        // Another path on the same host is another API.
        let otherPath = try AIEndpoint(address: "https://server.example/other/v1")
        #expect(try store.key(for: otherPath) == nil)
    }

    @Test func eachSecretIsReadFromTheStoreOnce() throws {
        let keychain = CountingSecretStore()
        try keychain.inner.setKey("invented-key", for: office)
        let store = CachingSecretStore(keychain)

        #expect(store.hasKey(for: office))
        #expect(keychain.reads == 0)
        #expect(try store.key(for: office) == "invented-key")
        #expect(try store.key(for: office) == "invented-key")
        #expect(keychain.reads == 1)
    }

    @Test func savingAndRemovingKeepTheMemoryCopyInStep() throws {
        let keychain = CountingSecretStore()
        let store = CachingSecretStore(keychain)

        try store.setKey("invented-key-1", for: office)
        #expect(try store.key(for: office) == "invented-key-1")
        #expect(try keychain.inner.key(for: office) == "invented-key-1")
        #expect(keychain.reads == 0)

        try store.setKey("invented-key-2", for: office)
        #expect(try store.key(for: office) == "invented-key-2")

        try store.removeKey(for: office)
        #expect(!store.hasKey(for: office))
        #expect(try store.key(for: office) == nil)
        #expect(!keychain.inner.hasKey(for: office))
    }

    @Test func aMissingSecretAndAFailedReadAreNotRemembered() throws {
        let keychain = CountingSecretStore()
        let store = CachingSecretStore(keychain)
        #expect(try store.key(for: office) == nil)
        try keychain.inner.setKey("invented-key", for: office)
        #expect(try store.key(for: office) == "invented-key")

        let denied = CountingSecretStore()
        try denied.inner.setKey("invented-key", for: home)
        denied.failReads(with: .denied)
        let cautious = CachingSecretStore(denied)
        #expect(throws: SecretStoreError.denied) { try cautious.key(for: home) }
        // Allowed the next time: the read goes to the store again.
        denied.failReads(with: nil)
        #expect(try cautious.key(for: home) == "invented-key")
        #expect(denied.reads == 2)
    }
}
