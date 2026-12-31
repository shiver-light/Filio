import Foundation
import SwiftData
import CryptoKit

public enum BackupRestoreMode: String, CaseIterable, Identifiable, Sendable {
    case merge
    case overwrite
    public var id: String { rawValue }
}

public enum BackupError: Error, LocalizedError, Sendable {
    case unsupportedVersion(Int)
    case corruptedArchive
    case invalidChecksum

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let v):
            return "Unsupported backup version: \(v)."
        case .corruptedArchive:
            return "The backup file is corrupted or not a valid Folio backup."
        case .invalidChecksum:
            return "Backup integrity check failed."
        }
    }
}

// MARK: - Serializable Archive DTOs

public struct FolioBackupArchive: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let appVersion: String
    public let exportedAt: Date
    public let payload: BackupPayload
    public let payloadSHA256: String

    public init(appVersion: String = "1.0.0", exportedAt: Date = Date(), payload: BackupPayload) throws {
        self.schemaVersion = Self.currentSchemaVersion
        self.appVersion = appVersion
        self.exportedAt = exportedAt
        self.payload = payload
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(payload)
        let digest = SHA256.hash(data: data)
        self.payloadSHA256 = digest.map { String(format: "%02x", $0) }.joined()
    }

    public func verifyIntegrity() throws {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw BackupError.unsupportedVersion(schemaVersion)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(payload)
        let digest = SHA256.hash(data: data)
        let computed = digest.map { String(format: "%02x", $0) }.joined()
        guard computed == payloadSHA256 else {
            throw BackupError.invalidChecksum
        }
    }
}

public struct BackupPayload: Codable, Equatable, Sendable {
    public let authorProfiles: [BackupAuthorProfile]
    public let poems: [BackupPoem]
    public let collections: [BackupCollection]
    public let readingProgress: [BackupReadingProgress]
    public let exportRecords: [BackupExportRecord]
}

public struct BackupAuthorProfile: Codable, Equatable, Sendable {
    public let id: UUID
    public let penName: String
    public let bio: String
    public let defaultFontStyleRaw: String
    public let defaultTypesettingData: Data?
    public let preferredLanguageRaw: String
    public let preferredAppearanceRaw: String
    public let promptCreationEnabled: Bool?
    public let updatedAt: Date
}

public struct BackupPoem: Codable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let body: String
    public let epigraph: String
    public let location: String
    public let writtenAt: Date
    public let createdAt: Date
    public let updatedAt: Date
    public let themeID: String?
    public let themeText: String?
    public let themeCategory: String?
    public let themeSelectedAt: Date?
    public let revisions: [BackupPoemRevision]
}

public struct BackupPoemRevision: Codable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let body: String
    public let epigraph: String
    public let location: String
    public let createdAt: Date
    public let note: String
}

public struct BackupCollection: Codable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let subtitle: String
    public let authorName: String
    public let summary: String
    public let versionLabel: String
    public let ownershipRaw: String
    public let sortOrder: Int?
    public let createdAt: Date
    public let updatedAt: Date
    public let coverStyleData: Data
    public let typesettingStyleData: Data
    public let items: [BackupCollectionItem]
    public let editions: [BackupEdition]
}

public struct BackupCollectionItem: Codable, Equatable, Sendable {
    public let id: UUID
    public let orderIndex: Int
    public let kindRaw: String
    public let title: String
    public let textContent: String
    public let epigraphOverride: String?
    public let imageData: Data?
    public let typesettingOverrideData: Data?
    public let poemId: UUID?
}

public struct BackupEdition: Codable, Equatable, Sendable {
    public let id: UUID
    public let versionNumber: String
    public let finalizedAt: Date
    public let collectionTitle: String
    public let collectionSubtitle: String
    public let authorName: String
    public let summary: String
    public let coverStyleData: Data
    public let typesettingStyleData: Data
    public let snapshotItemsData: Data
    public let giftEditions: [BackupGiftEdition]
}

public struct BackupGiftEdition: Codable, Equatable, Sendable {
    public let id: UUID
    public let giftCode: String
    public let recipientName: String
    public let dedicationMessage: String
    public let giftDate: Date
    public let showGiftCode: Bool
    public let createdAt: Date
}

public struct BackupReadingProgress: Codable, Equatable, Sendable {
    public let id: UUID
    public let targetKey: String
    public let currentPageIndex: Int
    public let totalPages: Int
    public let updatedAt: Date
}

public struct BackupExportRecord: Codable, Equatable, Sendable {
    public let id: UUID
    public let kindRaw: String
    public let title: String
    public let fileName: String
    public let fileSizeBytes: Int64
    public let createdAt: Date
}

public struct BackupImportSummary: Equatable, Sendable {
    public let poemsRestored: Int
    public let collectionsRestored: Int
    public let editionsRestored: Int

    public init(poemsRestored: Int, collectionsRestored: Int, editionsRestored: Int) {
        self.poemsRestored = poemsRestored
        self.collectionsRestored = collectionsRestored
        self.editionsRestored = editionsRestored
    }
}

// MARK: - Backup & Restore Service

public enum BackupService {
    @MainActor
    public static func exportBackupData(in context: ModelContext) throws -> Data {
        let profiles = (try? context.fetch(FetchDescriptor<AuthorProfile>())) ?? []
        let poems = (try? context.fetch(FetchDescriptor<Poem>())) ?? []
        let collections = (try? context.fetch(FetchDescriptor<Collection>())) ?? []
        let progress = (try? context.fetch(FetchDescriptor<ReadingProgress>())) ?? []
        let records = (try? context.fetch(FetchDescriptor<ExportRecord>())) ?? []

        let payload = BackupPayload(
            authorProfiles: profiles.map {
                BackupAuthorProfile(
                    id: $0.id,
                    penName: $0.penName,
                    bio: $0.bio,
                    defaultFontStyleRaw: $0.defaultFontStyleRaw,
                    defaultTypesettingData: $0.defaultTypesettingData,
                    preferredLanguageRaw: $0.preferredLanguageRaw,
                    preferredAppearanceRaw: $0.preferredAppearanceRaw,
                    promptCreationEnabled: $0.promptCreationEnabled,
                    updatedAt: $0.updatedAt
                )
            },
            poems: poems.map { p in
                BackupPoem(
                    id: p.id,
                    title: p.title,
                    body: p.body,
                    epigraph: p.epigraph,
                    location: p.location,
                    writtenAt: p.writtenAt,
                    createdAt: p.createdAt,
                    updatedAt: p.updatedAt,
                    themeID: p.themeID,
                    themeText: p.themeText,
                    themeCategory: p.themeCategory,
                    themeSelectedAt: p.themeSelectedAt,
                    revisions: p.revisions.map { r in
                        BackupPoemRevision(
                            id: r.id,
                            title: r.title,
                            body: r.body,
                            epigraph: r.epigraph,
                            location: r.location,
                            createdAt: r.createdAt,
                            note: r.note
                        )
                    }
                )
            },
            collections: collections.map { c in
                BackupCollection(
                    id: c.id,
                    title: c.title,
                    subtitle: c.subtitle,
                    authorName: c.authorName,
                    summary: c.summary,
                    versionLabel: c.versionLabel,
                    ownershipRaw: c.ownershipRaw,
                    sortOrder: c.sortOrder,
                    createdAt: c.createdAt,
                    updatedAt: c.updatedAt,
                    coverStyleData: c.coverStyleData,
                    typesettingStyleData: c.typesettingStyleData,
                    items: c.sortedItems.map { item in
                        BackupCollectionItem(
                            id: item.id,
                            orderIndex: item.orderIndex,
                            kindRaw: item.kindRaw,
                            title: item.title,
                            textContent: item.textContent,
                            epigraphOverride: item.epigraphOverride,
                            imageData: item.imageData,
                            typesettingOverrideData: item.typesettingOverrideData,
                            poemId: item.poem?.id
                        )
                    },
                    editions: c.editions.map { e in
                        BackupEdition(
                            id: e.id,
                            versionNumber: e.versionNumber,
                            finalizedAt: e.finalizedAt,
                            collectionTitle: e.collectionTitle,
                            collectionSubtitle: e.collectionSubtitle,
                            authorName: e.authorName,
                            summary: e.summary,
                            coverStyleData: e.coverStyleData,
                            typesettingStyleData: e.typesettingStyleData,
                            snapshotItemsData: e.snapshotItemsData,
                            giftEditions: e.giftEditions.map { g in
                                BackupGiftEdition(
                                    id: g.id,
                                    giftCode: g.giftCode,
                                    recipientName: g.recipientName,
                                    dedicationMessage: g.dedicationMessage,
                                    giftDate: g.giftDate,
                                    showGiftCode: g.showGiftCode,
                                    createdAt: g.createdAt
                                )
                            }
                        )
                    }
                )
            },
            readingProgress: progress.map {
                BackupReadingProgress(
                    id: $0.id,
                    targetKey: $0.targetKey,
                    currentPageIndex: $0.currentPageIndex,
                    totalPages: $0.totalPages,
                    updatedAt: $0.updatedAt
                )
            },
            exportRecords: records.map {
                BackupExportRecord(
                    id: $0.id,
                    kindRaw: $0.kindRaw,
                    title: $0.title,
                    fileName: $0.fileName,
                    fileSizeBytes: $0.fileSizeBytes,
                    createdAt: $0.createdAt
                )
            }
        )

        let archive = try FolioBackupArchive(payload: payload)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(archive)
    }

    /// Validates archive integrity & schema version without modifying the ModelContext.
    public static func validateBackupData(_ data: Data) throws -> FolioBackupArchive {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let archive: FolioBackupArchive
        do {
            archive = try decoder.decode(FolioBackupArchive.self, from: data)
        } catch {
            throw BackupError.corruptedArchive
        }
        try archive.verifyIntegrity()
        return archive
    }

    /// Restores data from validated backup JSON. Validation runs before any mutation so failed imports never corrupt existing data.
    @discardableResult
    @MainActor
    public static func restoreBackup(
        from data: Data,
        mode: BackupRestoreMode,
        in context: ModelContext
    ) throws -> BackupImportSummary {
        let archive = try validateBackupData(data)
        let payload = archive.payload

        if mode == .overwrite {
            // Clear existing entities only after full validation succeeded
            for item in (try? context.fetch(FetchDescriptor<GiftEdition>())) ?? [] { context.delete(item) }
            for item in (try? context.fetch(FetchDescriptor<Edition>())) ?? [] { context.delete(item) }
            for item in (try? context.fetch(FetchDescriptor<CollectionItem>())) ?? [] { context.delete(item) }
            for item in (try? context.fetch(FetchDescriptor<Collection>())) ?? [] { context.delete(item) }
            for item in (try? context.fetch(FetchDescriptor<PoemRevision>())) ?? [] { context.delete(item) }
            for item in (try? context.fetch(FetchDescriptor<Poem>())) ?? [] { context.delete(item) }
            for item in (try? context.fetch(FetchDescriptor<ReadingProgress>())) ?? [] { context.delete(item) }
            for item in (try? context.fetch(FetchDescriptor<ExportRecord>())) ?? [] { context.delete(item) }
            for item in (try? context.fetch(FetchDescriptor<AuthorProfile>())) ?? [] { context.delete(item) }
            try context.save()
        }

        // Build lookup of existing Poems for merge mode
        var poemMap: [UUID: Poem] = [:]
        for existing in (try? context.fetch(FetchDescriptor<Poem>())) ?? [] {
            poemMap[existing.id] = existing
        }

        var poemsRestored = 0
        for bp in payload.poems {
            if poemMap[bp.id] != nil && mode == .merge { continue }
            let poem = Poem(
                id: bp.id,
                title: bp.title,
                body: bp.body,
                epigraph: bp.epigraph,
                location: bp.location,
                writtenAt: bp.writtenAt,
                createdAt: bp.createdAt,
                updatedAt: bp.updatedAt,
                themeID: bp.themeID,
                themeText: bp.themeText,
                themeCategory: bp.themeCategory,
                themeSelectedAt: bp.themeSelectedAt
            )
            context.insert(poem)
            for br in bp.revisions {
                let rev = PoemRevision(
                    id: br.id,
                    title: br.title,
                    body: br.body,
                    epigraph: br.epigraph,
                    location: br.location,
                    createdAt: br.createdAt,
                    note: br.note,
                    poem: poem
                )
                context.insert(rev)
                poem.revisions.append(rev)
            }
            poemMap[poem.id] = poem
            poemsRestored += 1
        }

        let existingCollectionIDs = Set(((try? context.fetch(FetchDescriptor<Collection>())) ?? []).map(\.id))
        var collectionsRestored = 0
        var editionsRestored = 0

        for bc in payload.collections {
            if existingCollectionIDs.contains(bc.id) && mode == .merge { continue }
            let collection = Collection(
                id: bc.id,
                title: bc.title,
                subtitle: bc.subtitle,
                authorName: bc.authorName,
                summary: bc.summary,
                versionLabel: bc.versionLabel,
                ownership: CollectionOwnership(rawValue: bc.ownershipRaw) ?? .mine,
                createdAt: bc.createdAt,
                updatedAt: bc.updatedAt
            )
            collection.sortOrder = bc.sortOrder ?? 0
            collection.coverStyleData = bc.coverStyleData
            collection.typesettingStyleData = bc.typesettingStyleData
            context.insert(collection)

            for bi in bc.items {
                let item = CollectionItem(
                    id: bi.id,
                    orderIndex: bi.orderIndex,
                    kind: CollectionItemKind(rawValue: bi.kindRaw) ?? .poem,
                    title: bi.title,
                    textContent: bi.textContent,
                    epigraphOverride: bi.epigraphOverride ?? "",
                    imageData: bi.imageData,
                    poem: bi.poemId.flatMap { poemMap[$0] },
                    collection: collection
                )
                item.typesettingOverrideData = bi.typesettingOverrideData
                context.insert(item)
                collection.items.append(item)
            }

            for be in bc.editions {
                let edition = Edition(
                    id: be.id,
                    versionNumber: be.versionNumber,
                    finalizedAt: be.finalizedAt,
                    collectionTitle: be.collectionTitle,
                    collectionSubtitle: be.collectionSubtitle,
                    authorName: be.authorName,
                    summary: be.summary,
                    coverStyle: .default,
                    typesettingStyle: .default,
                    snapshotItems: [],
                    collection: collection
                )
                edition.coverStyleData = be.coverStyleData
                edition.typesettingStyleData = be.typesettingStyleData
                edition.snapshotItemsData = be.snapshotItemsData
                context.insert(edition)

                for bg in be.giftEditions {
                    let gift = GiftEdition(
                        id: bg.id,
                        giftCode: bg.giftCode,
                        recipientName: bg.recipientName,
                        dedicationMessage: bg.dedicationMessage,
                        giftDate: bg.giftDate,
                        showGiftCode: bg.showGiftCode,
                        createdAt: bg.createdAt,
                        edition: edition
                    )
                    context.insert(gift)
                    edition.giftEditions.append(gift)
                }

                collection.editions.append(edition)
                editionsRestored += 1
            }

            collectionsRestored += 1
        }

        // Restore AuthorProfile
        let existingProfiles = (try? context.fetch(FetchDescriptor<AuthorProfile>())) ?? []
        if existingProfiles.isEmpty, let firstProfile = payload.authorProfiles.first {
            let profile = AuthorProfile(
                id: firstProfile.id,
                penName: firstProfile.penName,
                bio: firstProfile.bio,
                defaultFontStyle: FolioFontStyle(rawValue: firstProfile.defaultFontStyleRaw) ?? .songti,
                preferredLanguage: AppLanguage(rawValue: firstProfile.preferredLanguageRaw) ?? .system,
                preferredAppearance: AppAppearance(rawValue: firstProfile.preferredAppearanceRaw) ?? .system,
                promptCreationEnabled: firstProfile.promptCreationEnabled ?? false,
                updatedAt: firstProfile.updatedAt
            )
            profile.defaultTypesettingData = firstProfile.defaultTypesettingData
            context.insert(profile)
        }

        // Restore ReadingProgress
        let existingProgressKeys = Set(((try? context.fetch(FetchDescriptor<ReadingProgress>())) ?? []).map(\.targetKey))
        for bp in payload.readingProgress where !existingProgressKeys.contains(bp.targetKey) {
            let prog = ReadingProgress(
                id: bp.id,
                targetKey: bp.targetKey,
                currentPageIndex: bp.currentPageIndex,
                totalPages: bp.totalPages,
                updatedAt: bp.updatedAt
            )
            context.insert(prog)
        }

        try context.save()
        return BackupImportSummary(
            poemsRestored: poemsRestored,
            collectionsRestored: collectionsRestored,
            editionsRestored: editionsRestored
        )
    }
}
