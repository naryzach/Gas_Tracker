import Foundation
import Security

public protocol SecretStore: Sendable {
    func get(_ key: String) -> String?
    /// - Returns: whether it was stored.
    @discardableResult
    func put(_ key: String, value: String?) -> Bool
}

public enum SecretKeys {
    public static let webDavPassword = "webdav_password"
}

/// Stores WebDAV credentials securely in Apple Keychain.
public final class KeychainSecretStore: SecretStore, @unchecked Sendable {
    private let service: String

    public init(service: String = "com.ryangustafson.GasTracker.secrets") {
        self.service = service
    }

    public func get(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    public func put(_ key: String, value: String?) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        guard let value else {
            let status = SecItemDelete(query as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let new: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        // The old one is only gone when the new one is stored.
        let status = SecItemUpdate(query as CFDictionary, new as CFDictionary)
        if status == errSecItemNotFound {
            return SecItemAdd(query.merging(new) { _, new in new } as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }
}

/// Thread-safe in-memory secret store for unit tests.
public final class InMemorySecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]

    public init() {}

    public func get(_ key: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return values[key]
    }

    @discardableResult
    public func put(_ key: String, value: String?) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        values[key] = value
        return true
    }
}
