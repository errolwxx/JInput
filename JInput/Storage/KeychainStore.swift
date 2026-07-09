import Foundation
import Security

@MainActor
final class KeychainStore {
    static let shared = KeychainStore()

    private let service: String
    private var cachedSecrets: [String: String] = [:]
    private var loadedAccounts = Set<String>()

    init(service: String = Bundle.main.bundleIdentifier ?? "JInput.MMVP") {
        self.service = service
    }

    func readAPIKey() throws -> String? {
        try readSecret(account: Accounts.openAIAPIKey)
    }

    func saveAPIKey(_ apiKey: String) throws {
        try saveSecret(apiKey, account: Accounts.openAIAPIKey)
    }

    func deleteAPIKey() throws {
        try deleteSecret(account: Accounts.openAIAPIKey)
    }

    func readProxyToken() throws -> String? {
        try readSecret(account: Accounts.proxyToken)
    }

    func saveProxyToken(_ token: String) throws {
        try saveSecret(token, account: Accounts.proxyToken)
    }

    func deleteProxyToken() throws {
        try deleteSecret(account: Accounts.proxyToken)
    }

    private func readSecret(account: String) throws -> String? {
        if loadedAccounts.contains(account) {
            return cachedSecrets[account]
        }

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
            cachedSecrets.removeValue(forKey: account)
            loadedAccounts.insert(account)
            return nil
        }
        guard status == errSecSuccess else {
            throw KeychainError.unhandledStatus(status)
        }
        guard
            let data = item as? Data,
            let value = String(data: data, encoding: .utf8)
        else {
            throw KeychainError.invalidData
        }

        cachedSecrets[account] = value
        loadedAccounts.insert(account)
        return value
    }

    private func saveSecret(_ secret: String, account: String) throws {
        let trimmedSecret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedSecret.isEmpty {
            try deleteSecret(account: account)
            return
        }

        let data = Data(trimmedSecret.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let update: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if updateStatus == errSecSuccess {
            cachedSecrets[account] = trimmedSecret
            loadedAccounts.insert(account)
            return
        }
        guard updateStatus == errSecItemNotFound else {
            throw KeychainError.unhandledStatus(updateStatus)
        }

        var newItem = query
        newItem[kSecValueData as String] = data
        newItem[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(newItem as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainError.unhandledStatus(addStatus)
        }
        cachedSecrets[account] = trimmedSecret
        loadedAccounts.insert(account)
    }

    private func deleteSecret(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unhandledStatus(status)
        }
        cachedSecrets.removeValue(forKey: account)
        loadedAccounts.insert(account)
    }
}

private extension KeychainStore {
    enum Accounts {
        static let openAIAPIKey = "openai-api-key"
        static let proxyToken = "proxy-token"
    }
}

enum KeychainError: LocalizedError {
    case invalidData
    case unhandledStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .invalidData:
            "The saved API key could not be read."
        case let .unhandledStatus(status):
            if let message = SecCopyErrorMessageString(status, nil) as String? {
                "Keychain error: \(message)"
            } else {
                "Keychain error (\(status))."
            }
        }
    }
}
