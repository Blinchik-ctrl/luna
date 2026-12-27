import Foundation
import Security

/// Keychain; если он недоступен (переподпись без entitlements), запасной вариант UserDefaults.
enum Secrets {
    private static let service = "com.example.luna"

    static func get(_ name: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: name, kSecReturnData as String: true]
        var out: AnyObject?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data { return String(data: d, encoding: .utf8) }
        return UserDefaults.standard.string(forKey: "secret." + name)
    }

    static func set(_ name: String, _ value: String) {
        delete(name)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: name, kSecValueData as String: Data(value.utf8),
                                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        if SecItemAdd(q as CFDictionary, nil) != errSecSuccess { UserDefaults.standard.set(value, forKey: "secret." + name) }
    }

    static func delete(_ name: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: name]
        SecItemDelete(q as CFDictionary)
        UserDefaults.standard.removeObject(forKey: "secret." + name)
    }
}
