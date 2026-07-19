import Foundation
import Security

// Used only once to move credentials saved by earlier releases into app preferences.
enum LegacyKeychainMigration {
    private static let service = "local.linkease.ssh"

    static func takePassword(for serverID: UUID) -> String? {
        let query = baseQuery(account: serverID.uuidString)
        var lookupQuery = query
        lookupQuery[kSecReturnData as String] = true
        lookupQuery[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(lookupQuery as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data, let password = String(data: data, encoding: .utf8) else {
            return nil
        }

        SecItemDelete(query as CFDictionary)
        return password
    }

    private static func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}
