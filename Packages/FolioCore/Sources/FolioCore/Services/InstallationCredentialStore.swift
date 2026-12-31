import Foundation
import Security

/// Per-device installation credential used to manage uploaded publications and shares
/// without requiring user accounts in V1.1.
///
/// Note on recovery: If the Keychain item is deleted (e.g., device wiped without encrypted backup),
/// management ownership of prior server publications cannot be recovered until optional account
/// binding is added in a future release.
public struct InstallationCredential: Codable, Equatable, Sendable {
    public let installationId: UUID
    public let managementToken: String
    public let createdAt: Date

    public init(installationId: UUID, managementToken: String, createdAt: Date = Date()) {
        self.installationId = installationId
        self.managementToken = managementToken
        self.createdAt = createdAt
    }
}

public protocol InstallationCredentialStoring: Sendable {
    func load() throws -> InstallationCredential?
    func save(_ credential: InstallationCredential) throws
    func delete() throws
}

public enum CredentialStoreError: LocalizedError, Sendable {
    case keychainFailure(OSStatus)
    case encodingFailure

    public var errorDescription: String? {
        switch self {
        case .keychainFailure(let status):
            return "Keychain error (status: \(status))"
        case .encodingFailure:
            return "Failed to encode or decode installation credential"
        }
    }
}

/// Keychain-backed store for the installation credential (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
public final class KeychainInstallationCredentialStore: InstallationCredentialStoring, @unchecked Sendable {
    private let service: String
    private let account: String

    public init(
        service: String = "com.folio.app.installation",
        account: String = "default-installation-credential"
    ) {
        self.service = service
        self.account = account
    }

    public func load() throws -> InstallationCredential? {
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
            throw CredentialStoreError.keychainFailure(status)
        }
        guard let data = item as? Data else {
            throw CredentialStoreError.encodingFailure
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(InstallationCredential.self, from: data)
    }

    public func save(_ credential: InstallationCredential) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(credential)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus != errSecItemNotFound {
            throw CredentialStoreError.keychainFailure(updateStatus)
        }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw CredentialStoreError.keychainFailure(addStatus)
        }
    }

    public func delete() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            throw CredentialStoreError.keychainFailure(status)
        }
    }
}

/// Thread-safe in-memory credential store for unit tests and previews.
public final class InMemoryInstallationCredentialStore: InstallationCredentialStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: InstallationCredential?

    public init(initial: InstallationCredential? = nil) {
        self.stored = initial
    }

    public func load() throws -> InstallationCredential? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    public func save(_ credential: InstallationCredential) throws {
        lock.lock()
        defer { lock.unlock() }
        stored = credential
    }

    public func delete() throws {
        lock.lock()
        defer { lock.unlock() }
        stored = nil
    }
}

public extension InstallationCredentialStoring {
    func exportJSONString() throws -> String? {
        guard let cred = try load() else { return nil }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(cred)
        return String(data: data, encoding: .utf8)
    }

    func importJSONString(_ json: String) throws -> InstallationCredential {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let cred = try decoder.decode(InstallationCredential.self, from: Data(json.utf8))
        try save(cred)
        return cred
    }
}
