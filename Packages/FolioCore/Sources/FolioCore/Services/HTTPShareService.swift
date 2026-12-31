import Foundation

/// Concrete `ShareService` backed by `HTTPPublicationService` and the `.folio` exchange protocol.
public final class HTTPShareService: ShareService, @unchecked Sendable {
    private let publicationService: PublicationServicing
    private let packageEncoder = FolioPackageEncoder()

    public init(publicationService: PublicationServicing) {
        self.publicationService = publicationService
    }

    public convenience init(
        baseURL: URL,
        session: URLSession = .shared,
        credentialStore: InstallationCredentialStoring = KeychainInstallationCredentialStore()
    ) {
        self.init(
            publicationService: HTTPPublicationService(
                baseURL: baseURL,
                session: session,
                credentialStore: credentialStore
            )
        )
    }

    public func uploadSnapshot(_ snapshot: WebCollectionSnapshot, options: ShareUploadOptions) async throws -> ShareLinkResult {
        if options.accessLevel == .passcodeProtected, (options.passcode ?? "").isEmpty {
            throw ShareServiceError.invalidPasscode
        }

        let dedication: FolioPackageDedication?
        if let recipient = options.recipientName, !recipient.isEmpty || !(options.dedicationMessage ?? "").isEmpty {
            dedication = FolioPackageDedication(
                giftCode: "SHARE-\(UUID().uuidString.prefix(8))",
                recipientName: recipient,
                dedicationMessage: options.dedicationMessage ?? "",
                showGiftCode: false
            )
        } else if let message = options.dedicationMessage, !message.isEmpty {
            dedication = FolioPackageDedication(
                giftCode: "SHARE-\(UUID().uuidString.prefix(8))",
                recipientName: "",
                dedicationMessage: message,
                showGiftCode: false
            )
        } else {
            dedication = nil
        }

        let packageData = try packageEncoder.encode(snapshot: snapshot, dedication: dedication)
        let publication = try await publicationService.uploadPackage(packageData)
        let share = try await publicationService.createShare(
            publicationId: publication.id,
            options: options,
            gift: nil,
            expiresInDays: nil,
            allowDownload: true
        )

        let linkString = share.webReaderUrl ?? share.shareUrl
        guard let url = URL(string: linkString) else {
            throw ShareServiceError.networkFailure("Invalid share URL returned by server")
        }

        return ShareLinkResult(
            shareId: share.shareId,
            url: url,
            accessLevel: mapAccessLevel(share.accessLevel),
            expiresAt: nil
        )
    }

    public func fetchSharedCollection(shareId: String, passcode: String?) async throws -> WebCollectionSnapshot {
        do {
            let package = try await publicationService.fetchSharedPackage(shareId: shareId, passcode: passcode)
            return package.toWebCollectionSnapshot()
        } catch let error as PublicationServiceError {
            throw mapToShareServiceError(error)
        }
    }

    public func updateAccess(shareId: String, options: ShareUploadOptions) async throws {
        do {
            _ = try await publicationService.updateShareAccess(
                shareId: shareId,
                options: options,
                expiresInDays: nil,
                allowDownload: nil
            )
        } catch let error as PublicationServiceError {
            throw mapToShareServiceError(error)
        }
    }

    public func revokeShare(shareId: String) async throws {
        do {
            try await publicationService.revokeShare(shareId: shareId)
        } catch let error as PublicationServiceError {
            throw mapToShareServiceError(error)
        }
    }

    private func mapAccessLevel(_ raw: String) -> ShareAccessLevel {
        switch raw {
        case "passcode": return .passcodeProtected
        case "private": return .privateOnly
        default: return .publicLink
        }
    }

    private func mapToShareServiceError(_ error: PublicationServiceError) -> ShareServiceError {
        switch error {
        case .passcodeRequired: return .invalidPasscode
        case .notFound, .shareRevoked: return .shareNotFound
        case .unauthorized, .forbidden: return .unauthorized
        default: return .networkFailure(error.localizedDescription)
        }
    }
}
