import Foundation
import Security

/// Secrets as generic passwords in the user's login Keychain.
///
/// The login Keychain rather than the Data Protection Keychain, which an ad hoc signed build of
/// the sandboxed app cannot use.
/// Checking that a secret exists, replacing it and deleting it never ask the user for anything;
/// reading its value may: macOS asks once for each signature. A build signed with a certificate
/// keeps its signature across rebuilds; an ad hoc signed one gets a new signature every time.
public struct KeychainSecretStore: SecretStore {
    private let service: String
    private let label: String

    /// - Parameters:
    ///   - service: groups the app's secrets; the app's bundle identifier.
    ///   - label: the item's name in Keychain Access and in the system's permission dialog.
    public init(service: String, label: String) {
        self.service = service
        self.label = label
    }

    private func query(for account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    public func hasSecret(for account: String) -> Bool {
        var query = query(for: account)
        // Attributes only: the value is not decrypted, so no permission is needed.
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    public func secret(for account: String) throws -> String? {
        var query = query(for: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            return (item as? Data).map { String(decoding: $0, as: UTF8.self) }
        case errSecItemNotFound:
            return nil
        case errSecAuthFailed, errSecUserCanceled, errSecInteractionNotAllowed:
            throw SecretStoreError.denied
        default:
            throw SecretStoreError.keychain(status: status)
        }
    }

    public func setSecret(_ secret: String, for account: String) throws {
        // Replaced by deleting and adding: changing the value of an item saved by an earlier build
        // would need the user's permission, deleting it does not.
        try removeSecret(for: account)
        var item = query(for: account)
        item[kSecAttrLabel as String] = label
        item[kSecValueData as String] = Data(secret.utf8)
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw SecretStoreError.keychain(status: status) }
    }

    public func removeSecret(for account: String) throws {
        let status = SecItemDelete(query(for: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SecretStoreError.keychain(status: status)
        }
    }
}
