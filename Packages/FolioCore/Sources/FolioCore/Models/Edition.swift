import Foundation
import SwiftData

/// Immutable finalized edition snapshot of a Collection.
@Model
public final class Edition {
    public var id: UUID = UUID()
    public var versionNumber: String = "v1.0"
    public var finalizedAt: Date = Date()
    public var collectionTitle: String = ""
    public var collectionSubtitle: String = ""
    public var authorName: String = ""
    public var summary: String = ""
    public var coverStyleData: Data = Data()
    public var typesettingStyleData: Data = Data()
    public var snapshotItemsData: Data = Data()
    public var collection: Collection?

    @Relationship(deleteRule: .cascade, inverse: \GiftEdition.edition)
    public var giftEditions: [GiftEdition] = []

    public init(
        id: UUID = UUID(),
        versionNumber: String,
        finalizedAt: Date = Date(),
        collectionTitle: String,
        collectionSubtitle: String = "",
        authorName: String = "",
        summary: String = "",
        coverStyle: CoverStyle,
        typesettingStyle: TypesettingStyle,
        snapshotItems: [EditionItemSnapshot],
        collection: Collection? = nil
    ) {
        self.id = id
        self.versionNumber = versionNumber
        self.finalizedAt = finalizedAt
        self.collectionTitle = collectionTitle
        self.collectionSubtitle = collectionSubtitle
        self.authorName = authorName
        self.summary = summary
        self.coverStyleData = (try? JSONEncoder().encode(coverStyle)) ?? Data()
        self.typesettingStyleData = (try? JSONEncoder().encode(typesettingStyle)) ?? Data()
        self.snapshotItemsData = (try? JSONEncoder().encode(snapshotItems)) ?? Data()
        self.collection = collection
    }

    public var coverStyle: CoverStyle {
        (try? JSONDecoder().decode(CoverStyle.self, from: coverStyleData)) ?? .default
    }

    public var typesettingStyle: TypesettingStyle {
        (try? JSONDecoder().decode(TypesettingStyle.self, from: typesettingStyleData)) ?? .default
    }

    public var snapshotItems: [EditionItemSnapshot] {
        ((try? JSONDecoder().decode([EditionItemSnapshot].self, from: snapshotItemsData)) ?? [])
            .sorted { $0.orderIndex < $1.orderIndex }
    }
}

/// Personalized gift record derived from an immutable Edition.
@Model
public final class GiftEdition {
    public var id: UUID = UUID()
    public var giftCode: String = ""
    public var recipientName: String = ""
    public var dedicationMessage: String = ""
    public var giftDate: Date = Date()
    public var showGiftCode: Bool = true
    public var createdAt: Date = Date()
    public var edition: Edition?

    public init(
        id: UUID = UUID(),
        giftCode: String,
        recipientName: String,
        dedicationMessage: String,
        giftDate: Date = Date(),
        showGiftCode: Bool = true,
        createdAt: Date = Date(),
        edition: Edition? = nil
    ) {
        self.id = id
        self.giftCode = giftCode
        self.recipientName = recipientName
        self.dedicationMessage = dedicationMessage
        self.giftDate = giftDate
        self.showGiftCode = showGiftCode
        self.createdAt = createdAt
        self.edition = edition
    }
}

/// Persisted reading position for a Collection draft or finalized Edition.
@Model
public final class ReadingProgress {
    public var id: UUID = UUID()
    public var targetKey: String = ""
    public var currentPageIndex: Int = 0
    public var totalPages: Int = 1
    public var updatedAt: Date = Date()

    public init(
        id: UUID = UUID(),
        targetKey: String,
        currentPageIndex: Int = 0,
        totalPages: Int = 1,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.targetKey = targetKey
        self.currentPageIndex = currentPageIndex
        self.totalPages = totalPages
        self.updatedAt = updatedAt
    }
}

/// Record of user-exported PDFs, poem images, gift PDFs, or backups.
@Model
public final class ExportRecord {
    public var id: UUID = UUID()
    public var kindRaw: String = ExportKind.pdfCollection.rawValue
    public var title: String = ""
    public var fileName: String = ""
    public var fileSizeBytes: Int64 = 0
    public var createdAt: Date = Date()

    public init(
        id: UUID = UUID(),
        kind: ExportKind,
        title: String,
        fileName: String,
        fileSizeBytes: Int64 = 0,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kindRaw = kind.rawValue
        self.title = title
        self.fileName = fileName
        self.fileSizeBytes = fileSizeBytes
        self.createdAt = createdAt
    }

    public var kind: ExportKind {
        ExportKind(rawValue: kindRaw) ?? .pdfCollection
    }
}
