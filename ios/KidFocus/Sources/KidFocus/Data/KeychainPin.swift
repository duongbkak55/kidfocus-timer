// KeychainPin — lưu SHA-256 hex của PIN phụ huynh trong Keychain (port SettingsDataStore PIN
// của Android). Plaintext không bao giờ được ghi ra đĩa; hash khớp cloud nên sync được.

import Foundation
import Security

final class KeychainPin: @unchecked Sendable {
    private let service = "com.kidfocusstudio.timer"
    private let account = "parent_pin"

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    /// Đọc hash đã lưu (SHA-256 hex), nil nếu chưa đặt PIN.
    func readHash() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data,
              let hash = String(data: data, encoding: .utf8) else { return nil }
        return hash
    }

    /// Lưu hash (đã băm SHA-256 hex) với accessibility WhenUnlockedThisDeviceOnly.
    func saveHash(_ hash: String) {
        guard let data = hash.data(using: .utf8) else { return }
        delete()
        let attributes: [String: Any] = baseQuery.merging([
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]) { _, new in new }
        SecItemAdd(attributes as CFDictionary, nil)
    }

    func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }
}
