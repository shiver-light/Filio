import Foundation

/// Access level for future web gift sharing.
public enum ShareAccessLevel: String, Codable, CaseIterable, Sendable {
    case publicLink
    case passcodeProtected
    case privateOnly
}

/// Serializable book snapshot payload reserved for future server upload and web reader rendering.
public struct WebCollectionSnapshot: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let editionId: UUID
    public let title: String
    public let subtitle: String
    public let authorName: String
    public let summary: String
    public let versionNumber: String
    public let finalizedAt: Date
    public let coverStyle: CoverStyle
    public let typesettingStyle: TypesettingStyle
    public let items: [EditionItemSnapshot]

    public init(
        schemaVersion: Int = 1,
        editionId: UUID,
        title: String,
        subtitle: String,
        authorName: String,
        summary: String,
        versionNumber: String,
        finalizedAt: Date,
        coverStyle: CoverStyle,
        typesettingStyle: TypesettingStyle,
        items: [EditionItemSnapshot]
    ) {
        self.schemaVersion = schemaVersion
        self.editionId = editionId
        self.title = title
        self.subtitle = subtitle
        self.authorName = authorName
        self.summary = summary
        self.versionNumber = versionNumber
        self.finalizedAt = finalizedAt
        self.coverStyle = coverStyle
        self.typesettingStyle = typesettingStyle
        self.items = items
    }

    @MainActor
    public init(edition: Edition) {
        self.schemaVersion = 1
        self.editionId = edition.id
        self.title = edition.collectionTitle
        self.subtitle = edition.collectionSubtitle
        self.authorName = edition.authorName
        self.summary = edition.summary
        self.versionNumber = edition.versionNumber
        self.finalizedAt = edition.finalizedAt
        self.coverStyle = edition.coverStyle
        self.typesettingStyle = edition.typesettingStyle
        self.items = edition.snapshotItems
    }
}

/// Reserved metadata for future online sharing of finalized editions.
public struct ShareLinkResult: Codable, Equatable, Sendable {
    public let shareId: String
    public let url: URL
    public let accessLevel: ShareAccessLevel
    public let expiresAt: Date?

    public init(
        shareId: String,
        url: URL,
        accessLevel: ShareAccessLevel = .publicLink,
        expiresAt: Date? = nil
    ) {
        self.shareId = shareId
        self.url = url
        self.accessLevel = accessLevel
        self.expiresAt = expiresAt
    }
}

public struct ShareUploadOptions: Codable, Equatable, Sendable {
    public var accessLevel: ShareAccessLevel
    public var passcode: String?
    public var recipientName: String?
    public var dedicationMessage: String?

    public init(
        accessLevel: ShareAccessLevel = .publicLink,
        passcode: String? = nil,
        recipientName: String? = nil,
        dedicationMessage: String? = nil
    ) {
        self.accessLevel = accessLevel
        self.passcode = passcode
        self.recipientName = recipientName
        self.dedicationMessage = dedicationMessage
    }
}

public enum ShareServiceError: Error, LocalizedError, Equatable, Sendable {
    case offlineOnlyV1
    case invalidPasscode
    case shareNotFound
    case unauthorized
    case networkFailure(String)

    public var errorDescription: String? {
        switch self {
        case .offlineOnlyV1:
            return "Web sharing requires a backend service and is reserved for a future release."
        case .invalidPasscode:
            return "A valid passcode is required to access this shared collection."
        case .shareNotFound:
            return "The requested share does not exist or has been revoked."
        case .unauthorized:
            return "Not authorized to manage this share."
        case .networkFailure(let detail):
            return "Share network error: \(detail)"
        }
    }
}

/// Reserved protocol for future cloud sync and web gift reader sharing.
/// V1.0 operates strictly offline and does not expose unimplemented share URLs in the UI.
public protocol ShareService: Sendable {
    func uploadSnapshot(_ snapshot: WebCollectionSnapshot, options: ShareUploadOptions) async throws -> ShareLinkResult
    func fetchSharedCollection(shareId: String, passcode: String?) async throws -> WebCollectionSnapshot
    func updateAccess(shareId: String, options: ShareUploadOptions) async throws
    func revokeShare(shareId: String) async throws
}
