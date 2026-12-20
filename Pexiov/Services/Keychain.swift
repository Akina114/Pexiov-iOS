import Foundation
import Security
import PexiovCore

/// Keychain 读写：AI API Key 与 pixiv 令牌只落在这里，不写明文偏好、不进日志。
enum KeychainStore {
    static let service = "com.nexio.pixiv.ios"

    private static func baseQuery(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
    }

    @discardableResult
    static func set(_ value: String, forKey key: String) -> Bool {
        setData(Data(value.utf8), forKey: key)
    }

    @discardableResult
    static func set(_ value: Int64, forKey key: String) -> Bool {
        set(String(value), forKey: key)
    }

    private static func setData(_ data: Data, forKey key: String) -> Bool {
        let query = baseQuery(key)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    static func string(forKey key: String) -> String? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func int64(forKey key: String) -> Int64 {
        guard let raw = string(forKey: key) else { return 0 }
        return Int64(raw) ?? 0
    }

    static func delete(_ key: String) {
        SecItemDelete(baseQuery(key) as CFDictionary)
    }
}
