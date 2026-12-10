import Foundation
import Security

/// Small wrapper around the iOS Keychain, for the server API key: it must not sit in
/// UserDefaults (plain file) nor in the code (public repo).
enum Keychain {
    static func get(_ key: String) -> String? {
        var query = base(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Stores `value`, or removes the item when it is empty.
    static func set(_ value: String, for key: String) {
        SecItemDelete(base(key) as CFDictionary)
        guard !value.isEmpty else { return }
        var item = base(key)
        item[kSecValueData as String] = Data(value.utf8)
        // Readable once the phone has been unlocked after a reboot, even screen locked (uploads in the car).
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }

    private static func base(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "CarDash",
         kSecAttrAccount as String: key]
    }
}
