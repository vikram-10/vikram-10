import Foundation
import Security

/// Encrypted storage for API credentials.
///
/// These were previously in UserDefaults, which is a plist in the app
/// container: unencrypted, included in unencrypted backups, and readable by
/// anything with filesystem access. API keys belong in the Keychain.
///
/// `kSecAttrAccessibleAfterFirstUnlock` lets background tasks (HealthKit
/// observers, step reminders) read the key without the device being unlocked,
/// while still keeping it encrypted at rest.
enum KeychainStore {

    private static let service = "com.vikrambalaji.spotter.credentials"

    enum Key: String, CaseIterable {
        case awsAccessKeyID = "aws_access_key_id"
        case awsSecretAccessKey = "aws_secret_access_key"
        case awsSessionToken = "aws_session_token"
        case anthropicAPIKey = "anthropic_api_key"
    }

    @discardableResult
    static func set(_ value: String?, for key: Key) -> Bool {
        guard let value, !value.isEmpty else { return remove(key) }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]

        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecSuccess { return true }
        if status == errSecItemNotFound {
            return SecItemAdd(query.merging(attributes) { a, _ in a } as CFDictionary, nil) == errSecSuccess
        }
        return false
    }

    static func get(_ key: Key) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let s = String(data: data, encoding: .utf8),
              !s.isEmpty
        else { return nil }
        return s
    }

    @discardableResult
    static func remove(_ key: Key) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    /// One-time move of anything previously written to UserDefaults, then
    /// scrubs the plaintext copy.
    static func migrateFromUserDefaults() {
        let defaults = UserDefaults.standard
        for key in Key.allCases {
            guard let legacy = defaults.string(forKey: key.rawValue), !legacy.isEmpty else { continue }
            if get(key) == nil { set(legacy, for: key) }
            defaults.removeObject(forKey: key.rawValue)
        }
    }

    /// Masked form for display, so a key is recognisable without being readable.
    static func masked(_ key: Key) -> String? {
        guard let v = get(key) else { return nil }
        guard v.count > 8 else { return "••••" }
        return "\(v.prefix(4))••••\(v.suffix(4))"
    }
}
