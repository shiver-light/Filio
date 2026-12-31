import Compression
import CryptoKit
import Foundation

// MARK: - Constants & Errors

public enum FolioPackageConstants {
    public static let formatIdentifier = "folio-package"
    public static let currentSchemaVersion = 1
    public static let maxArchiveBytes = 32 * 1024 * 1024
    public static let maxUncompressedBytes = 64 * 1024 * 1024
    public static let maxSingleEntryBytes = 16 * 1024 * 1024
    public static let maxEntryCount = 512
}

public enum FolioPackageError: LocalizedError, Equatable, Sendable {
    case invalidArchive(String)
    case unsafePath(String)
    case unsupportedSchemaVersion(Int)
    case missingRequiredEntry(String)
    case checksumMismatch(path: String)
    case sizeLimitExceeded(String)
    case corruptedJSON(path: String, detail: String)

    public var errorDescription: String? {
        switch self {
        case .invalidArchive(let reason):
            return "Invalid .folio archive: \(reason)"
        case .unsafePath(let path):
            return "Unsafe path in .folio archive: \(path)"
        case .unsupportedSchemaVersion(let version):
            return "Unsupported .folio schemaVersion: \(version)"
        case .missingRequiredEntry(let name):
            return "Missing required .folio entry: \(name)"
        case .checksumMismatch(let path):
            return "SHA-256 checksum mismatch for \(path)"
        case .sizeLimitExceeded(let detail):
            return "Size limit exceeded: \(detail)"
        case .corruptedJSON(let path, let detail):
            return "Corrupted JSON in \(path): \(detail)"
        }
    }
}

// MARK: - Package Models

public struct FolioPackageEntryChecksum: Codable, Equatable, Sendable {
    public let path: String
    public let sha256: String
    public let sizeBytes: Int
    public let contentType: String

    public init(path: String, sha256: String, sizeBytes: Int, contentType: String) {
        self.path = path
        self.sha256 = sha256
        self.sizeBytes = sizeBytes
        self.contentType = contentType
    }
}

public struct FolioPackageAssetChecksum: Codable, Equatable, Sendable {
    public let assetId: String
    public let path: String
    public let sha256: String
    public let sizeBytes: Int
    public let contentType: String

    public init(assetId: String, path: String, sha256: String, sizeBytes: Int, contentType: String) {
        self.assetId = assetId
        self.path = path
        self.sha256 = sha256
        self.sizeBytes = sizeBytes
        self.contentType = contentType
    }
}

public struct FolioPackageManifest: Codable, Equatable, Sendable {
    public let format: String
    public let schemaVersion: Int
    public let packageId: UUID
    public let editionId: UUID
    public let versionNumber: String
    public let finalizedAt: Date
    public let packagedAt: Date
    public let title: String
    public let subtitle: String
    public let authorName: String
    public let summary: String
    public let itemCount: Int
    public let hasDedication: Bool
    public let entries: [FolioPackageEntryChecksum]
    public let assets: [FolioPackageAssetChecksum]

    public init(
        format: String = FolioPackageConstants.formatIdentifier,
        schemaVersion: Int = FolioPackageConstants.currentSchemaVersion,
        packageId: UUID = UUID(),
        editionId: UUID,
        versionNumber: String,
        finalizedAt: Date,
        packagedAt: Date = Date(),
        title: String,
        subtitle: String,
        authorName: String,
        summary: String,
        itemCount: Int,
        hasDedication: Bool,
        entries: [FolioPackageEntryChecksum],
        assets: [FolioPackageAssetChecksum]
    ) {
        self.format = format
        self.schemaVersion = schemaVersion
        self.packageId = packageId
        self.editionId = editionId
        self.versionNumber = versionNumber
        self.finalizedAt = finalizedAt
        self.packagedAt = packagedAt
        self.title = title
        self.subtitle = subtitle
        self.authorName = authorName
        self.summary = summary
        self.itemCount = itemCount
        self.hasDedication = hasDedication
        self.entries = entries
        self.assets = assets
    }
}

public struct FolioPackageContentItem: Codable, Equatable, Sendable {
    public let id: UUID
    public let sortOrder: Int
    public let nodeType: CollectionItemKind
    public let title: String
    public let body: String
    public let epigraph: String
    public let authorLocation: String
    public let writtenDate: Date?
    public let imageAssetPath: String?
    public let overrideTypesetting: TypesettingStyle?
    public let themeID: String?
    public let themeText: String?
    public let themeCategory: String?
    public let themeSelectedAt: Date?

    public init(
        id: UUID,
        sortOrder: Int,
        nodeType: CollectionItemKind,
        title: String,
        body: String,
        epigraph: String,
        authorLocation: String,
        writtenDate: Date?,
        imageAssetPath: String?,
        overrideTypesetting: TypesettingStyle?,
        themeID: String? = nil,
        themeText: String? = nil,
        themeCategory: String? = nil,
        themeSelectedAt: Date? = nil
    ) {
        self.id = id
        self.sortOrder = sortOrder
        self.nodeType = nodeType
        self.title = title
        self.body = body
        self.epigraph = epigraph
        self.authorLocation = authorLocation
        self.writtenDate = writtenDate
        self.imageAssetPath = imageAssetPath
        self.overrideTypesetting = overrideTypesetting
        self.themeID = themeID
        self.themeText = themeText
        self.themeCategory = themeCategory
        self.themeSelectedAt = themeSelectedAt
    }
}

public struct FolioPackageContent: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let editionId: UUID
    public let items: [FolioPackageContentItem]

    public init(schemaVersion: Int = FolioPackageConstants.currentSchemaVersion, editionId: UUID, items: [FolioPackageContentItem]) {
        self.schemaVersion = schemaVersion
        self.editionId = editionId
        self.items = items
    }
}

public struct FolioPackageCover: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let style: CoverStyle
    public let coverImageAssetPath: String?

    public init(schemaVersion: Int = FolioPackageConstants.currentSchemaVersion, style: CoverStyle, coverImageAssetPath: String?) {
        self.schemaVersion = schemaVersion
        self.style = style
        self.coverImageAssetPath = coverImageAssetPath
    }
}

public struct FolioPackageLayout: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let style: TypesettingStyle

    public init(schemaVersion: Int = FolioPackageConstants.currentSchemaVersion, style: TypesettingStyle) {
        self.schemaVersion = schemaVersion
        self.style = style
    }
}

public struct FolioPackageDedication: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let giftId: UUID
    public let giftCode: String
    public let recipientName: String
    public let dedicationMessage: String
    public let giftDate: Date
    public let showGiftCode: Bool

    public init(
        schemaVersion: Int = FolioPackageConstants.currentSchemaVersion,
        giftId: UUID = UUID(),
        giftCode: String,
        recipientName: String,
        dedicationMessage: String,
        giftDate: Date = Date(),
        showGiftCode: Bool = true
    ) {
        self.schemaVersion = schemaVersion
        self.giftId = giftId
        self.giftCode = giftCode
        self.recipientName = recipientName
        self.dedicationMessage = dedicationMessage
        self.giftDate = giftDate
        self.showGiftCode = showGiftCode
    }
}

/// Decoded in-memory representation of a `.folio` exchange package.
public struct FolioPackage: Equatable, Sendable {
    public let manifest: FolioPackageManifest
    public let content: FolioPackageContent
    public let cover: FolioPackageCover
    public let layout: FolioPackageLayout
    public let dedication: FolioPackageDedication?
    public let assets: [String: Data]

    public init(
        manifest: FolioPackageManifest,
        content: FolioPackageContent,
        cover: FolioPackageCover,
        layout: FolioPackageLayout,
        dedication: FolioPackageDedication?,
        assets: [String: Data]
    ) {
        self.manifest = manifest
        self.content = content
        self.cover = cover
        self.layout = layout
        self.dedication = dedication
        self.assets = assets
    }

    /// Reconstructs a `WebCollectionSnapshot` with inline image data restored from `assets/`.
    public func toWebCollectionSnapshot() -> WebCollectionSnapshot {
        var restoredCoverStyle = cover.style
        if let coverPath = cover.coverImageAssetPath, let data = assets[coverPath] {
            restoredCoverStyle.imageData = data
        }

        let restoredItems: [EditionItemSnapshot] = content.items.map { item in
            let imageData = item.imageAssetPath.flatMap { assets[$0] }
            return EditionItemSnapshot(
                id: item.id,
                orderIndex: item.sortOrder,
                kind: item.nodeType,
                title: item.title,
                textContent: item.body,
                epigraph: item.epigraph,
                location: item.authorLocation,
                writtenAt: item.writtenDate,
                imageData: imageData,
                typesettingOverride: item.overrideTypesetting,
                themeID: item.themeID,
                themeText: item.themeText,
                themeCategory: item.themeCategory,
                themeSelectedAt: item.themeSelectedAt
            )
        }

        return WebCollectionSnapshot(
            schemaVersion: manifest.schemaVersion,
            editionId: manifest.editionId,
            title: manifest.title,
            subtitle: manifest.subtitle,
            authorName: manifest.authorName,
            summary: manifest.summary,
            versionNumber: manifest.versionNumber,
            finalizedAt: manifest.finalizedAt,
            coverStyle: restoredCoverStyle,
            typesettingStyle: layout.style,
            items: restoredItems
        )
    }
}

// MARK: - Encoder

/// Encodes an immutable `Edition` or `WebCollectionSnapshot` (and optional `GiftEdition` dedication)
/// into a self-contained, checksum-verified `.folio` ZIP package.
public struct FolioPackageEncoder: Sendable {
    public init() {}

    public func encode(
        edition: Edition,
        gift: GiftEdition? = nil,
        packageId: UUID = UUID(),
        packagedAt: Date = Date()
    ) throws -> Data {
        let dedication = gift.map {
            FolioPackageDedication(
                giftId: $0.id,
                giftCode: $0.giftCode,
                recipientName: $0.recipientName,
                dedicationMessage: $0.dedicationMessage,
                giftDate: $0.giftDate,
                showGiftCode: $0.showGiftCode
            )
        }
        let snapshot = WebCollectionSnapshot(
            schemaVersion: FolioPackageConstants.currentSchemaVersion,
            editionId: edition.id,
            title: edition.collectionTitle,
            subtitle: edition.collectionSubtitle,
            authorName: edition.authorName,
            summary: edition.summary,
            versionNumber: edition.versionNumber,
            finalizedAt: edition.finalizedAt,
            coverStyle: edition.coverStyle,
            typesettingStyle: edition.typesettingStyle,
            items: edition.snapshotItems
        )
        return try encode(
            snapshot: snapshot,
            dedication: dedication,
            packageId: packageId,
            packagedAt: packagedAt
        )
    }

    public func encode(
        snapshot: WebCollectionSnapshot,
        dedication: FolioPackageDedication? = nil,
        packageId: UUID = UUID(),
        packagedAt: Date = Date()
    ) throws -> Data {
        var zipEntries: [(path: String, data: Data)] = []
        var entryChecksums: [FolioPackageEntryChecksum] = []
        var assetChecksums: [FolioPackageAssetChecksum] = []

        // 1. Extract cover image asset if present
        var cleanCoverStyle = snapshot.coverStyle
        var coverAssetPath: String?
        if let coverImg = snapshot.coverStyle.imageData, !coverImg.isEmpty {
            let ext = detectImageExtension(coverImg)
            let path = "assets/cover-image.\(ext)"
            let contentType = mimeType(forExtension: ext)
            zipEntries.append((path: path, data: coverImg))
            assetChecksums.append(
                FolioPackageAssetChecksum(
                    assetId: "cover-image",
                    path: path,
                    sha256: sha256Hex(coverImg),
                    sizeBytes: coverImg.count,
                    contentType: contentType
                )
            )
            cleanCoverStyle.imageData = nil
            coverAssetPath = path
        }

        // 2. Extract content item image assets & build content items
        let sortedItems = snapshot.items.sorted { $0.orderIndex < $1.orderIndex }
        var contentItems: [FolioPackageContentItem] = []
        for item in sortedItems {
            var itemAssetPath: String?
            if let imgData = item.imageData, !imgData.isEmpty {
                let ext = detectImageExtension(imgData)
                let assetId = "insert-\(item.id.uuidString.lowercased())"
                let path = "assets/\(assetId).\(ext)"
                zipEntries.append((path: path, data: imgData))
                assetChecksums.append(
                    FolioPackageAssetChecksum(
                        assetId: assetId,
                        path: path,
                        sha256: sha256Hex(imgData),
                        sizeBytes: imgData.count,
                        contentType: mimeType(forExtension: ext)
                    )
                )
                itemAssetPath = path
            }

            contentItems.append(
                FolioPackageContentItem(
                    id: item.id,
                    sortOrder: item.orderIndex,
                    nodeType: item.kind,
                    title: item.title,
                    body: item.textContent,
                    epigraph: item.epigraph,
                    authorLocation: item.location,
                    writtenDate: item.writtenAt,
                    imageAssetPath: itemAssetPath,
                    overrideTypesetting: item.typesettingOverride,
                    themeID: item.themeID,
                    themeText: item.themeText,
                    themeCategory: item.themeCategory,
                    themeSelectedAt: item.themeSelectedAt
                )
            )
        }

        let encoder = Self.makeJSONEncoder()

        // 3. Encode content.json, cover.json, layout.json, optional dedication.json
        let contentObj = FolioPackageContent(editionId: snapshot.editionId, items: contentItems)
        let contentData = try encoder.encode(contentObj)
        zipEntries.append((path: "content.json", data: contentData))
        entryChecksums.append(
            FolioPackageEntryChecksum(
                path: "content.json",
                sha256: sha256Hex(contentData),
                sizeBytes: contentData.count,
                contentType: "application/json"
            )
        )

        let coverObj = FolioPackageCover(style: cleanCoverStyle, coverImageAssetPath: coverAssetPath)
        let coverData = try encoder.encode(coverObj)
        zipEntries.append((path: "cover.json", data: coverData))
        entryChecksums.append(
            FolioPackageEntryChecksum(
                path: "cover.json",
                sha256: sha256Hex(coverData),
                sizeBytes: coverData.count,
                contentType: "application/json"
            )
        )

        let layoutObj = FolioPackageLayout(style: snapshot.typesettingStyle)
        let layoutData = try encoder.encode(layoutObj)
        zipEntries.append((path: "layout.json", data: layoutData))
        entryChecksums.append(
            FolioPackageEntryChecksum(
                path: "layout.json",
                sha256: sha256Hex(layoutData),
                sizeBytes: layoutData.count,
                contentType: "application/json"
            )
        )

        if let dedication {
            let dedicationData = try encoder.encode(dedication)
            zipEntries.append((path: "dedication.json", data: dedicationData))
            entryChecksums.append(
                FolioPackageEntryChecksum(
                    path: "dedication.json",
                    sha256: sha256Hex(dedicationData),
                    sizeBytes: dedicationData.count,
                    contentType: "application/json"
                )
            )
        }

        // 4. Build manifest.json
        let manifest = FolioPackageManifest(
            packageId: packageId,
            editionId: snapshot.editionId,
            versionNumber: snapshot.versionNumber,
            finalizedAt: snapshot.finalizedAt,
            packagedAt: packagedAt,
            title: snapshot.title,
            subtitle: snapshot.subtitle,
            authorName: snapshot.authorName,
            summary: snapshot.summary,
            itemCount: contentItems.count,
            hasDedication: dedication != nil,
            entries: entryChecksums,
            assets: assetChecksums
        )
        let manifestData = try encoder.encode(manifest)
        // Put manifest.json first in archive for fast inspection
        zipEntries.insert((path: "manifest.json", data: manifestData), at: 0)

        let totalUncompressed = zipEntries.reduce(0) { $0 + $1.data.count }
        if totalUncompressed > FolioPackageConstants.maxUncompressedBytes {
            throw FolioPackageError.sizeLimitExceeded("Total uncompressed size \(totalUncompressed) exceeds limit")
        }
        if zipEntries.count > FolioPackageConstants.maxEntryCount {
            throw FolioPackageError.sizeLimitExceeded("Entry count \(zipEntries.count) exceeds limit")
        }

        let archive = FolioZipArchive.build(entries: zipEntries)
        if archive.count > FolioPackageConstants.maxArchiveBytes {
            throw FolioPackageError.sizeLimitExceeded("Archive size \(archive.count) exceeds limit")
        }
        return archive
    }

    private static func makeJSONEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func detectImageExtension(_ data: Data) -> String {
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
        if data.starts(with: [0xFF, 0xD8, 0xFF]) { return "jpg" }
        if data.count >= 12,
           let riff = String(data: data.subdata(in: 0..<4), encoding: .ascii), riff == "RIFF",
           let webp = String(data: data.subdata(in: 8..<12), encoding: .ascii), webp == "WEBP" {
            return "webp"
        }
        return "jpg"
    }

    private func mimeType(forExtension ext: String) -> String {
        switch ext {
        case "png": return "image/png"
        case "webp": return "image/webp"
        default: return "image/jpeg"
        }
    }
}

// MARK: - Decoder

/// Decodes and validates a `.folio` ZIP package, enforcing path safety, size bounds,
/// schema compatibility, and SHA-256 checksums for every entry and asset.
public struct FolioPackageDecoder: Sendable {
    public init() {}

    public func decode(_ data: Data) throws -> FolioPackage {
        if data.count > FolioPackageConstants.maxArchiveBytes {
            throw FolioPackageError.sizeLimitExceeded("Archive exceeds \(FolioPackageConstants.maxArchiveBytes) bytes")
        }

        let entries = try FolioZipArchive.extract(data)
        let decoder = Self.makeJSONDecoder()

        guard let manifestData = entries["manifest.json"] else {
            throw FolioPackageError.missingRequiredEntry("manifest.json")
        }
        let manifest: FolioPackageManifest
        do {
            manifest = try decoder.decode(FolioPackageManifest.self, from: manifestData)
        } catch {
            throw FolioPackageError.corruptedJSON(path: "manifest.json", detail: error.localizedDescription)
        }

        guard manifest.format == FolioPackageConstants.formatIdentifier else {
            throw FolioPackageError.invalidArchive("Unexpected format '\(manifest.format)'")
        }
        guard manifest.schemaVersion == FolioPackageConstants.currentSchemaVersion else {
            throw FolioPackageError.unsupportedSchemaVersion(manifest.schemaVersion)
        }

        // Verify all declared JSON entry checksums
        var verifiedEntries: Set<String> = []
        for entryMeta in manifest.entries {
            guard isAllowedArchivePath(entryMeta.path) else {
                throw FolioPackageError.unsafePath(entryMeta.path)
            }
            guard let raw = entries[entryMeta.path] else {
                throw FolioPackageError.missingRequiredEntry(entryMeta.path)
            }
            if raw.count != entryMeta.sizeBytes || sha256Hex(raw) != entryMeta.sha256 {
                throw FolioPackageError.checksumMismatch(path: entryMeta.path)
            }
            verifiedEntries.insert(entryMeta.path)
        }

        for required in ["content.json", "cover.json", "layout.json"] {
            if !verifiedEntries.contains(required) {
                throw FolioPackageError.missingRequiredEntry(required)
            }
        }

        let content: FolioPackageContent
        do {
            content = try decoder.decode(FolioPackageContent.self, from: entries["content.json"]!)
        } catch {
            throw FolioPackageError.corruptedJSON(path: "content.json", detail: error.localizedDescription)
        }

        let cover: FolioPackageCover
        do {
            cover = try decoder.decode(FolioPackageCover.self, from: entries["cover.json"]!)
        } catch {
            throw FolioPackageError.corruptedJSON(path: "cover.json", detail: error.localizedDescription)
        }

        let layout: FolioPackageLayout
        do {
            layout = try decoder.decode(FolioPackageLayout.self, from: entries["layout.json"]!)
        } catch {
            throw FolioPackageError.corruptedJSON(path: "layout.json", detail: error.localizedDescription)
        }

        var dedication: FolioPackageDedication?
        if manifest.hasDedication || entries["dedication.json"] != nil {
            guard verifiedEntries.contains("dedication.json"), let dedData = entries["dedication.json"] else {
                throw FolioPackageError.missingRequiredEntry("dedication.json")
            }
            do {
                dedication = try decoder.decode(FolioPackageDedication.self, from: dedData)
            } catch {
                throw FolioPackageError.corruptedJSON(path: "dedication.json", detail: error.localizedDescription)
            }
        }

        // Verify all declared assets
        var assets: [String: Data] = [:]
        for assetMeta in manifest.assets {
            guard isAllowedAssetPath(assetMeta.path) else {
                throw FolioPackageError.unsafePath(assetMeta.path)
            }
            guard let raw = entries[assetMeta.path] else {
                throw FolioPackageError.missingRequiredEntry(assetMeta.path)
            }
            if raw.count != assetMeta.sizeBytes || sha256Hex(raw) != assetMeta.sha256 {
                throw FolioPackageError.checksumMismatch(path: assetMeta.path)
            }
            assets[assetMeta.path] = raw
        }

        return FolioPackage(
            manifest: manifest,
            content: content,
            cover: cover,
            layout: layout,
            dedication: dedication,
            assets: assets
        )
    }

    private static func makeJSONDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func isAllowedArchivePath(_ path: String) -> Bool {
        guard !path.isEmpty,
              !path.hasPrefix("/"),
              !path.contains(".."),
              !path.contains("\\"),
              !path.contains("\0") else {
            return false
        }
        if ["manifest.json", "content.json", "cover.json", "layout.json", "dedication.json"].contains(path) {
            return true
        }
        return isAllowedAssetPath(path)
    }

    private func isAllowedAssetPath(_ path: String) -> Bool {
        guard path.hasPrefix("assets/"),
              !path.contains(".."),
              !path.contains("\\"),
              !path.contains("\0") else {
            return false
        }
        let remainder = String(path.dropFirst("assets/".count))
        guard !remainder.isEmpty, !remainder.contains("/") else {
            return false
        }
        let lower = remainder.lowercased()
        return lower.hasSuffix(".png") || lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") || lower.hasSuffix(".webp")
    }
}

// MARK: - Minimal Pure-Swift ZIP Reader/Writer

enum FolioZipArchive {
    static func build(entries: [(path: String, data: Data)]) -> Data {
        var archive = Data()
        var centralDirectory = Data()

        for entry in entries {
            let nameData = Data(entry.path.utf8)
            let data = entry.data
            let crc = crc32(data)
            let size = UInt32(data.count)
            let localHeaderOffset = UInt32(archive.count)

            // Local file header (30 bytes + filename)
            archive.appendUInt32(0x04034B50)
            archive.appendUInt16(20)
            archive.appendUInt16(0x0800) // UTF-8 flag
            archive.appendUInt16(0) // STORE
            archive.appendUInt16(0)
            archive.appendUInt16(0)
            archive.appendUInt32(crc)
            archive.appendUInt32(size)
            archive.appendUInt32(size)
            archive.appendUInt16(UInt16(nameData.count))
            archive.appendUInt16(0)
            archive.append(nameData)
            archive.append(data)

            // Central directory header (46 bytes + filename)
            centralDirectory.appendUInt32(0x02014B50)
            centralDirectory.appendUInt16(20)
            centralDirectory.appendUInt16(20)
            centralDirectory.appendUInt16(0x0800)
            centralDirectory.appendUInt16(0) // STORE
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt32(crc)
            centralDirectory.appendUInt32(size)
            centralDirectory.appendUInt32(size)
            centralDirectory.appendUInt16(UInt16(nameData.count))
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt32(0)
            centralDirectory.appendUInt32(localHeaderOffset)
            centralDirectory.append(nameData)
        }

        let cdOffset = UInt32(archive.count)
        let cdSize = UInt32(centralDirectory.count)
        archive.append(centralDirectory)

        // End of central directory (22 bytes)
        archive.appendUInt32(0x06054B50)
        archive.appendUInt16(0)
        archive.appendUInt16(0)
        archive.appendUInt16(UInt16(entries.count))
        archive.appendUInt16(UInt16(entries.count))
        archive.appendUInt32(cdSize)
        archive.appendUInt32(cdOffset)
        archive.appendUInt16(0)

        return archive
    }

    static func extract(_ data: Data) throws -> [String: Data] {
        // Locate End of Central Directory (0x06054B50)
        guard data.count >= 22 else {
            throw FolioPackageError.invalidArchive("Archive too small")
        }

        let minOffset = max(0, data.count - 65_557)
        var eocdOffset: Int?
        var idx = data.count - 22
        while idx >= minOffset {
            if data.readUInt32(at: idx) == 0x06054B50 {
                eocdOffset = idx
                break
            }
            idx -= 1
        }

        guard let eocd = eocdOffset else {
            throw FolioPackageError.invalidArchive("Missing End of Central Directory")
        }

        let entryCount = Int(data.readUInt16(at: eocd + 10))
        let cdSize = Int(data.readUInt32(at: eocd + 12))
        let cdOffset = Int(data.readUInt32(at: eocd + 16))

        if entryCount > FolioPackageConstants.maxEntryCount {
            throw FolioPackageError.sizeLimitExceeded("Entry count \(entryCount) exceeds \(FolioPackageConstants.maxEntryCount)")
        }
        guard cdOffset >= 0, cdSize >= 0, cdOffset + cdSize <= eocd else {
            throw FolioPackageError.invalidArchive("Invalid Central Directory bounds")
        }

        var result: [String: Data] = [:]
        var cursor = cdOffset
        var totalUncompressed = 0

        for _ in 0..<entryCount {
            guard cursor + 46 <= cdOffset + cdSize else {
                throw FolioPackageError.invalidArchive("Truncated Central Directory entry")
            }
            guard data.readUInt32(at: cursor) == 0x02014B50 else {
                throw FolioPackageError.invalidArchive("Invalid Central Directory signature")
            }

            let compressionMethod = data.readUInt16(at: cursor + 10)
            let expectedCRC = data.readUInt32(at: cursor + 16)
            let compressedSize = Int(data.readUInt32(at: cursor + 20))
            let uncompressedSize = Int(data.readUInt32(at: cursor + 24))
            let nameLen = Int(data.readUInt16(at: cursor + 28))
            let extraLen = Int(data.readUInt16(at: cursor + 30))
            let commentLen = Int(data.readUInt16(at: cursor + 32))
            let localOffset = Int(data.readUInt32(at: cursor + 42))

            let headerEnd = cursor + 46 + nameLen + extraLen + commentLen
            guard headerEnd <= cdOffset + cdSize else {
                throw FolioPackageError.invalidArchive("Central Directory name out of bounds")
            }

            let nameData = data.subdata(in: (cursor + 46)..<(cursor + 46 + nameLen))
            guard let name = String(data: nameData, encoding: .utf8) else {
                throw FolioPackageError.invalidArchive("Non-UTF8 entry name")
            }
            cursor = headerEnd

            // Skip directory entries
            if name.hasSuffix("/") { continue }

            guard isValidRelativePath(name) else {
                throw FolioPackageError.unsafePath(name)
            }
            if uncompressedSize > FolioPackageConstants.maxSingleEntryBytes {
                throw FolioPackageError.sizeLimitExceeded("Entry '\(name)' exceeds \(FolioPackageConstants.maxSingleEntryBytes) bytes")
            }
            totalUncompressed += uncompressedSize
            if totalUncompressed > FolioPackageConstants.maxUncompressedBytes {
                throw FolioPackageError.sizeLimitExceeded("Total uncompressed bytes exceed \(FolioPackageConstants.maxUncompressedBytes)")
            }

            // Read local header
            guard localOffset >= 0, localOffset + 30 <= cdOffset else {
                throw FolioPackageError.invalidArchive("Invalid local header offset for \(name)")
            }
            guard data.readUInt32(at: localOffset) == 0x04034B50 else {
                throw FolioPackageError.invalidArchive("Invalid local header signature for \(name)")
            }
            let localNameLen = Int(data.readUInt16(at: localOffset + 26))
            let localExtraLen = Int(data.readUInt16(at: localOffset + 28))
            let payloadStart = localOffset + 30 + localNameLen + localExtraLen
            let payloadEnd = payloadStart + compressedSize
            guard payloadStart >= 0, payloadEnd <= cdOffset else {
                throw FolioPackageError.invalidArchive("Payload out of bounds for \(name)")
            }

            let compressedPayload = data.subdata(in: payloadStart..<payloadEnd)
            let payload: Data
            switch compressionMethod {
            case 0: // STORE
                payload = compressedPayload
            case 8: // DEFLATE (raw)
                payload = try inflateRawDeflate(compressedPayload, expectedSize: uncompressedSize)
            default:
                throw FolioPackageError.invalidArchive("Unsupported ZIP compression method \(compressionMethod)")
            }

            guard payload.count == uncompressedSize else {
                throw FolioPackageError.invalidArchive("Decompressed size mismatch for \(name)")
            }
            guard crc32(payload) == expectedCRC else {
                throw FolioPackageError.checksumMismatch(path: name)
            }
            result[name] = payload
        }

        return result
    }

    private static func isValidRelativePath(_ path: String) -> Bool {
        guard !path.isEmpty,
              !path.hasPrefix("/"),
              !path.contains(".."),
              !path.contains("\\"),
              !path.contains("\0") else {
            return false
        }
        let allowedRoots = ["manifest.json", "content.json", "cover.json", "layout.json", "dedication.json"]
        if allowedRoots.contains(path) { return true }
        if path.hasPrefix("assets/") {
            let file = String(path.dropFirst("assets/".count))
            return !file.isEmpty && !file.contains("/")
        }
        return false
    }

    private static func inflateRawDeflate(_ compressed: Data, expectedSize: Int) throws -> Data {
        if expectedSize == 0 { return Data() }
        let capacity = max(expectedSize, 1)
        var output = Data(count: capacity)
        let decompressedSize = compressed.withUnsafeBytes { srcPtr -> Int in
            guard let srcBase = srcPtr.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                return 0
            }
            return output.withUnsafeMutableBytes { dstPtr -> Int in
                guard let dstBase = dstPtr.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                    return 0
                }
                return compression_decode_buffer(
                    dstBase,
                    capacity,
                    srcBase,
                    compressed.count,
                    nil,
                    COMPRESSION_ZLIB
                )
            }
        }
        guard decompressedSize == expectedSize else {
            throw FolioPackageError.invalidArchive("Failed to inflate DEFLATE entry")
        }
        return output.prefix(decompressedSize)
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                let mask = (crc & 1) == 1 ? UInt32(0xEDB88320) : 0
                crc = (crc >> 1) ^ mask
            }
        }
        return ~crc
    }
}

private extension Data {
    mutating func appendUInt16(_ value: UInt16) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }

    mutating func appendUInt32(_ value: UInt32) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }

    func readUInt16(at offset: Int) -> UInt16 {
        let b0 = UInt16(self[offset])
        let b1 = UInt16(self[offset + 1]) << 8
        return b0 | b1
    }

    func readUInt32(at offset: Int) -> UInt32 {
        let b0 = UInt32(self[offset])
        let b1 = UInt32(self[offset + 1]) << 8
        let b2 = UInt32(self[offset + 2]) << 16
        let b3 = UInt32(self[offset + 3]) << 24
        return b0 | b1 | b2 | b3
    }
}
