import Foundation
import Security

/// Profile keys, kept on this device only and never backed up or synchronized.
nonisolated enum Keychain {
    struct Failure: Error {
        let status: OSStatus
    }

    private static let service = "com.stephanepaquet.Orbit.profile"

    static func save(_ data: Data, account: String) throws {
        remove(account: account)
        var item = query(account)
        item[kSecValueData] = data
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    /// Returns nil only when the item does not exist.
    static func load(account: String) throws -> Data? {
        var item = query(account)
        item[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(item as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw Failure(status: status) }
        return result as? Data
    }

    static func remove(account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }

    /// Clears keys left by an earlier installation.
    static func removeAll() {
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service] as CFDictionary)
    }

    private static func query(_ account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }
}
