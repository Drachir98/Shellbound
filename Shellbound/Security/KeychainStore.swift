import Foundation
import Security

enum KeychainError: LocalizedError {
    case encodingFailed
    case unexpectedStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "Failed to encode secret material as UTF-8."
        case .unexpectedStatus(let status):
            if let message = SecCopyErrorMessageString(status, nil) as String? {
                return "Keychain error (\(status)): \(message)"
            }
            return "Keychain error (\(status))."
        }
    }
}

final class KeychainStore: @unchecked Sendable {
    private let service = "com.shellbound.ipad.credentials"

    // MARK: - Host Passwords

    func savePassword(_ password: String, forHostID hostID: UUID) throws {
        try saveString(password, account: passwordAccount(for: hostID))
    }

    func loadPassword(forHostID hostID: UUID) throws -> String? {
        try loadString(account: passwordAccount(for: hostID))
    }

    func deletePassword(forHostID hostID: UUID) throws {
        try deleteItem(account: passwordAccount(for: hostID))
    }

    func hasPassword(forHostID hostID: UUID) -> Bool {
        (try? loadPassword(forHostID: hostID)) != nil
    }

    // MARK: - SSH Private Keys

    func savePrivateKeyPEM(_ pem: String, forKeyID keyID: UUID) throws {
        try saveString(pem, account: privateKeyAccount(for: keyID))
    }

    func loadPrivateKeyPEM(forKeyID keyID: UUID) throws -> String? {
        try loadString(account: privateKeyAccount(for: keyID))
    }

    func deletePrivateKeyMaterial(forKeyID keyID: UUID) throws {
        try deleteItem(account: privateKeyAccount(for: keyID))
        try deleteItem(account: keyPassphraseAccount(for: keyID))
    }

    // MARK: - SSH Key Passphrases

    func saveKeyPassphrase(_ passphrase: String, forKeyID keyID: UUID) throws {
        try saveString(passphrase, account: keyPassphraseAccount(for: keyID))
    }

    func loadKeyPassphrase(forKeyID keyID: UUID) throws -> String? {
        try loadString(account: keyPassphraseAccount(for: keyID))
    }

    func deleteKeyPassphrase(forKeyID keyID: UUID) throws {
        try deleteItem(account: keyPassphraseAccount(for: keyID))
    }

    // MARK: - Account Naming

    private func passwordAccount(for hostID: UUID) -> String {
        "host.password.\(hostID.uuidString)"
    }

    private func privateKeyAccount(for keyID: UUID) -> String {
        "sshkey.pem.\(keyID.uuidString)"
    }

    private func keyPassphraseAccount(for keyID: UUID) -> String {
        "sshkey.passphrase.\(keyID.uuidString)"
    }

    // MARK: - Low-Level Security.framework Operations

    private func saveString(_ value: String, account: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.encodingFailed
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError.unexpectedStatus(addStatus)
            }
            return
        }

        throw KeychainError.unexpectedStatus(updateStatus)
    }

    private func loadString(account: String) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
        guard let data = item as? Data, let value = String(data: data, encoding: .utf8) else {
            return nil
        }
        return value
    }

    private func deleteItem(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}
