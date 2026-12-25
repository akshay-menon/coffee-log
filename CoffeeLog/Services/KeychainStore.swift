import Foundation
import Security

/// Minimal Keychain wrapper for small secrets (the Anthropic API key).
/// Items are stored for this device only and are never synced or backed up in plain text.
nonisolated enum KeychainStore {
    private static let service = "com.akshaymenon.CoffeeLog"

    static func read(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ value: String, for account: String) -> Bool {
        delete(account)
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    static func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// The Anthropic API key, entered in Settings and kept in the Keychain.
nonisolated enum APIKeyStore {
    private static let account = "anthropic-api-key"

    @concurrent static func load() async -> String? {
        guard let key = KeychainStore.read(account)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty else { return nil }
        return key
    }

    @discardableResult
    static func save(_ key: String) -> Bool {
        KeychainStore.save(key.trimmingCharacters(in: .whitespacesAndNewlines), for: account)
    }

    static func remove() {
        KeychainStore.delete(account)
    }
}
