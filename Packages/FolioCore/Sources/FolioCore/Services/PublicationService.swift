import Foundation

// MARK: - API DTOs

public struct InstallationRegistrationResponse: Codable, Equatable, Sendable {
    public let installationId: UUID
    public let managementToken: String
    public let createdAt: Date

    public init(installationId: UUID, managementToken: String, createdAt: Date) {
        self.installationId = installationId
        self.managementToken = managementToken
        self.createdAt = createdAt
    }
}

public struct PublicationSummary: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let editionId: UUID
    public let title: String
    public let subtitle: String
    public let authorName: String
    public let versionNumber: String
    public let itemCount: Int
    public let packageSizeBytes: Int
    public let packageSha256: String
    public let createdAt: Date

    public init(
        id: UUID,
        editionId: UUID,
        title: String,
        subtitle: String,
        authorName: String,
        versionNumber: String,
        itemCount: Int,
        packageSizeBytes: Int,
        packageSha256: String,
        createdAt: Date
    ) {
        self.id = id
        self.editionId = editionId
        self.title = title
        self.subtitle = subtitle
        self.authorName = authorName
        self.versionNumber = versionNumber
        self.itemCount = itemCount
        self.packageSizeBytes = packageSizeBytes
        self.packageSha256 = packageSha256
        self.createdAt = createdAt
    }
}

public struct CreateShareRequest: Codable, Equatable, Sendable {
    public let accessLevel: String
    public let passcode: String?
    public let recipientName: String?
    public let dedicationMessage: String?
    public let giftCode: String?
    public let showGiftCode: Bool
    public let expiresInDays: Int?
    public let allowDownload: Bool?

    public init(
        accessLevel: String,
        passcode: String? = nil,
        recipientName: String? = nil,
        dedicationMessage: String? = nil,
        giftCode: String? = nil,
        showGiftCode: Bool = false,
        expiresInDays: Int? = nil,
        allowDownload: Bool? = true
    ) {
        self.accessLevel = accessLevel
        self.passcode = passcode
        self.recipientName = recipientName
        self.dedicationMessage = dedicationMessage
        self.giftCode = giftCode
        self.showGiftCode = showGiftCode
        self.expiresInDays = expiresInDays
        self.allowDownload = allowDownload
    }
}

public struct UpdateShareAccessRequest: Codable, Equatable, Sendable {
    public let accessLevel: String
    public let passcode: String?
    public let expiresInDays: Int?
    public let allowDownload: Bool?

    public init(
        accessLevel: String,
        passcode: String? = nil,
        expiresInDays: Int? = nil,
        allowDownload: Bool? = nil
    ) {
        self.accessLevel = accessLevel
        self.passcode = passcode
        self.expiresInDays = expiresInDays
        self.allowDownload = allowDownload
    }
}

public struct PublicationShareRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: String { shareId }
    public let shareId: String
    public let publicationId: UUID
    public let accessLevel: String
    public let requiresPasscode: Bool
    public let recipientName: String?
    public let hasDedication: Bool
    public let allowDownload: Bool?
    public let isRevoked: Bool
    public let isExpired: Bool?
    public let expiresAt: Date?
    public let shareUrl: String
    public let webReaderUrl: String?
    public let createdAt: Date
    public let revokedAt: Date?
    public let publicationTitle: String?
    public let publicationAuthor: String?
    public let publicationVersion: String?

    public init(
        shareId: String,
        publicationId: UUID,
        accessLevel: String,
        requiresPasscode: Bool,
        recipientName: String?,
        hasDedication: Bool,
        allowDownload: Bool? = true,
        isRevoked: Bool,
        isExpired: Bool? = false,
        expiresAt: Date? = nil,
        shareUrl: String,
        webReaderUrl: String? = nil,
        createdAt: Date,
        revokedAt: Date?,
        publicationTitle: String? = nil,
        publicationAuthor: String? = nil,
        publicationVersion: String? = nil
    ) {
        self.shareId = shareId
        self.publicationId = publicationId
        self.accessLevel = accessLevel
        self.requiresPasscode = requiresPasscode
        self.recipientName = recipientName
        self.hasDedication = hasDedication
        self.allowDownload = allowDownload
        self.isRevoked = isRevoked
        self.isExpired = isExpired
        self.expiresAt = expiresAt
        self.shareUrl = shareUrl
        self.webReaderUrl = webReaderUrl
        self.createdAt = createdAt
        self.revokedAt = revokedAt
        self.publicationTitle = publicationTitle
        self.publicationAuthor = publicationAuthor
        self.publicationVersion = publicationVersion
    }
}

public struct ShareStatusResponse: Codable, Equatable, Sendable {
    public let shareId: String
    public let title: String
    public let authorName: String
    public let versionNumber: String
    public let accessLevel: String
    public let requiresPasscode: Bool
    public let isRevoked: Bool
    public let createdAt: Date

    public init(
        shareId: String,
        title: String,
        authorName: String,
        versionNumber: String,
        accessLevel: String,
        requiresPasscode: Bool,
        isRevoked: Bool,
        createdAt: Date
    ) {
        self.shareId = shareId
        self.title = title
        self.authorName = authorName
        self.versionNumber = versionNumber
        self.accessLevel = accessLevel
        self.requiresPasscode = requiresPasscode
        self.isRevoked = isRevoked
        self.createdAt = createdAt
    }
}

public struct APIErrorResponse: Codable, Equatable, Sendable {
    public let code: String
    public let message: String
    public let requestId: String?
}

public enum PublicationServiceError: LocalizedError, Equatable, Sendable {
    case invalidURL
    case unauthorized
    case forbidden
    case notFound
    case passcodeRequired
    case shareRevoked
    case rateLimited
    case serverError(statusCode: Int, code: String, message: String)
    case networkFailure(String)
    case decodingFailure(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid server URL"
        case .unauthorized:
            return "Missing or invalid installation credential"
        case .forbidden:
            return "You do not have permission to access this resource"
        case .notFound:
            return "Requested publication or share was not found"
        case .passcodeRequired:
            return "A valid passcode is required to view this shared book"
        case .shareRevoked:
            return "This share has been revoked by the author"
        case .rateLimited:
            return "Too many requests; please try again shortly"
        case .serverError(let status, let code, let message):
            return "Server error (\(status) \(code)): \(message)"
        case .networkFailure(let detail):
            return "Network error: \(detail)"
        case .decodingFailure(let detail):
            return "Response decoding error: \(detail)"
        }
    }
}

// MARK: - Protocol

public protocol PublicationServicing: Sendable {
    func ensureRegistered() async throws -> InstallationCredential
    func uploadPackage(_ packageData: Data) async throws -> PublicationSummary
    func uploadEdition(_ edition: Edition, gift: GiftEdition?) async throws -> PublicationSummary
    func listPublications() async throws -> [PublicationSummary]
    func listShares() async throws -> [PublicationShareRecord]
    func deletePublication(id: UUID) async throws
    func createShare(publicationId: UUID, options: ShareUploadOptions, gift: GiftEdition?, expiresInDays: Int?, allowDownload: Bool) async throws -> PublicationShareRecord
    func fetchShareStatus(shareId: String) async throws -> ShareStatusResponse
    func fetchSharedPackage(shareId: String, passcode: String?) async throws -> FolioPackage
    func updateShareAccess(shareId: String, options: ShareUploadOptions, expiresInDays: Int?, allowDownload: Bool?) async throws -> PublicationShareRecord
    func revokeShare(shareId: String) async throws
    func healthCheck() async throws -> Bool
}

// MARK: - HTTP Client Implementation

public final class HTTPPublicationService: PublicationServicing, @unchecked Sendable {
    private let baseURL: URL
    private let session: URLSession
    private let credentialStore: InstallationCredentialStoring
    private let encoder = FolioPackageEncoder()
    private let decoder = FolioPackageDecoder()
    private let maxRetries: Int
    private let retryDelayNanoseconds: UInt64

    public init(
        baseURL: URL,
        session: URLSession = .shared,
        credentialStore: InstallationCredentialStoring = KeychainInstallationCredentialStore(),
        maxRetries: Int = 2,
        retryDelayNanoseconds: UInt64 = 250_000_000
    ) {
        self.baseURL = baseURL
        self.session = session
        self.credentialStore = credentialStore
        self.maxRetries = max(0, maxRetries)
        self.retryDelayNanoseconds = retryDelayNanoseconds
    }

    public func ensureRegistered() async throws -> InstallationCredential {
        if let existing = try credentialStore.load() {
            return existing
        }
        let url = try endpointURL("/api/v1/installations/register")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)

        let (data, _) = try await performWithRetry(request)
        let reg = try decodeJSON(InstallationRegistrationResponse.self, from: data)
        let credential = InstallationCredential(
            installationId: reg.installationId,
            managementToken: reg.managementToken,
            createdAt: reg.createdAt
        )
        try credentialStore.save(credential)
        return credential
    }

    public func uploadPackage(_ packageData: Data) async throws -> PublicationSummary {
        let credential = try await ensureRegistered()
        let url = try endpointURL("/api/v1/publications")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(credential.managementToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.folio+zip", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = packageData

        let (data, _) = try await performWithRetry(request)
        return try decodeJSON(PublicationSummary.self, from: data)
    }

    public func uploadEdition(_ edition: Edition, gift: GiftEdition? = nil) async throws -> PublicationSummary {
        let packageData = try encoder.encode(edition: edition, gift: gift)
        return try await uploadPackage(packageData)
    }

    public func listPublications() async throws -> [PublicationSummary] {
        let credential = try await ensureRegistered()
        let url = try endpointURL("/api/v1/publications")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(credential.managementToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, _) = try await performWithRetry(request)
        struct ListWrapper: Codable { let publications: [PublicationSummary] }
        return try decodeJSON(ListWrapper.self, from: data).publications
    }

    public func listShares() async throws -> [PublicationShareRecord] {
        let credential = try await ensureRegistered()
        let url = try endpointURL("/api/v1/shares")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(credential.managementToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, _) = try await performWithRetry(request)
        struct SharesWrapper: Codable { let shares: [PublicationShareRecord] }
        return try decodeJSON(SharesWrapper.self, from: data).shares
    }

    public func deletePublication(id: UUID) async throws {
        let credential = try await ensureRegistered()
        let url = try endpointURL("/api/v1/publications/\(id.uuidString.lowercased())")
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(credential.managementToken)", forHTTPHeaderField: "Authorization")
        _ = try await performWithRetry(request)
    }

    public func createShare(
        publicationId: UUID,
        options: ShareUploadOptions,
        gift: GiftEdition? = nil,
        expiresInDays: Int? = nil,
        allowDownload: Bool = true
    ) async throws -> PublicationShareRecord {
        let credential = try await ensureRegistered()
        let url = try endpointURL("/api/v1/publications/\(publicationId.uuidString.lowercased())/shares")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(credential.managementToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let payload = CreateShareRequest(
            accessLevel: mapAccessLevel(options.accessLevel),
            passcode: options.passcode,
            recipientName: options.recipientName ?? gift?.recipientName,
            dedicationMessage: options.dedicationMessage ?? gift?.dedicationMessage,
            giftCode: gift?.giftCode,
            showGiftCode: gift?.showGiftCode ?? false,
            expiresInDays: expiresInDays,
            allowDownload: allowDownload
        )
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, _) = try await performWithRetry(request)
        return try decodeJSON(PublicationShareRecord.self, from: data)
    }

    public func fetchShareStatus(shareId: String) async throws -> ShareStatusResponse {
        let url = try endpointURL("/api/v1/shares/\(shareId)/status")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, _) = try await performWithRetry(request)
        return try decodeJSON(ShareStatusResponse.self, from: data)
    }

    public func fetchSharedPackage(shareId: String, passcode: String? = nil) async throws -> FolioPackage {
        let url = try endpointURL("/api/v1/shares/\(shareId)/package")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/vnd.folio+zip", forHTTPHeaderField: "Accept")
        if let passcode, !passcode.isEmpty {
            request.setValue(passcode, forHTTPHeaderField: "X-Share-Passcode")
        }

        let (data, _) = try await performWithRetry(request)
        return try decoder.decode(data)
    }

    public func updateShareAccess(
        shareId: String,
        options: ShareUploadOptions,
        expiresInDays: Int? = nil,
        allowDownload: Bool? = nil
    ) async throws -> PublicationShareRecord {
        let credential = try await ensureRegistered()
        let url = try endpointURL("/api/v1/shares/\(shareId)")
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("Bearer \(credential.managementToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let payload = UpdateShareAccessRequest(
            accessLevel: mapAccessLevel(options.accessLevel),
            passcode: options.passcode,
            expiresInDays: expiresInDays,
            allowDownload: allowDownload
        )
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, _) = try await performWithRetry(request)
        return try decodeJSON(PublicationShareRecord.self, from: data)
    }

    public func revokeShare(shareId: String) async throws {
        let credential = try await ensureRegistered()
        let url = try endpointURL("/api/v1/shares/\(shareId)/revoke")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(credential.managementToken)", forHTTPHeaderField: "Authorization")
        _ = try await performWithRetry(request)
    }

    public func healthCheck() async throws -> Bool {
        let url = try endpointURL("/healthz")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        let (_, response) = try await performWithRetry(request)
        return response.statusCode == 200
    }

    // MARK: - Helpers

    private func endpointURL(_ path: String) throws -> URL {
        let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard let url = URL(string: trimmed, relativeTo: baseURL)?.absoluteURL else {
            throw PublicationServiceError.invalidURL
        }
        return url
    }

    private func mapAccessLevel(_ level: ShareAccessLevel) -> String {
        switch level {
        case .publicLink: return "public"
        case .passcodeProtected: return "passcode"
        case .privateOnly: return "private"
        }
    }

    private func performWithRetry(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var attempt = 0
        while true {
            do {
                let (data, rawResponse) = try await session.data(for: request)
                guard let http = rawResponse as? HTTPURLResponse else {
                    throw PublicationServiceError.networkFailure("Non-HTTP response")
                }

                if (200..<300).contains(http.statusCode) {
                    return (data, http)
                }

                // Retry transient 5xx responses
                if http.statusCode >= 500 && attempt < maxRetries {
                    attempt += 1
                    try await Task.sleep(nanoseconds: retryDelayNanoseconds * UInt64(attempt))
                    continue
                }

                throw mapHTTPError(statusCode: http.statusCode, data: data)
            } catch let error as PublicationServiceError {
                throw error
            } catch {
                if attempt < maxRetries, isTransientNetworkError(error) {
                    attempt += 1
                    try await Task.sleep(nanoseconds: retryDelayNanoseconds * UInt64(attempt))
                    continue
                }
                throw PublicationServiceError.networkFailure(error.localizedDescription)
            }
        }
    }

    private func isTransientNetworkError(_ error: Error) -> Bool {
        let ns = error as NSError
        guard ns.domain == NSURLErrorDomain else { return false }
        let transientCodes: Set<Int> = [
            NSURLErrorTimedOut,
            NSURLErrorCannotConnectToHost,
            NSURLErrorNetworkConnectionLost,
            NSURLErrorNotConnectedToInternet
        ]
        return transientCodes.contains(ns.code)
    }

    private func mapHTTPError(statusCode: Int, data: Data) -> PublicationServiceError {
        let apiErr = try? JSONDecoder().decode(APIErrorResponse.self, from: data)
        let code = apiErr?.code ?? "http_\(statusCode)"
        let message = apiErr?.message ?? HTTPURLResponse.localizedString(forStatusCode: statusCode)

        switch (statusCode, code) {
        case (401, "passcode_required"), (403, "invalid_passcode"):
            return .passcodeRequired
        case (401, _):
            return .unauthorized
        case (403, _):
            return .forbidden
        case (404, _):
            return .notFound
        case (410, _):
            return .shareRevoked
        case (429, _):
            return .rateLimited
        default:
            return .serverError(statusCode: statusCode, code: code, message: message)
        }
    }

    private func decodeJSON<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw PublicationServiceError.decodingFailure(error.localizedDescription)
        }
    }
}
