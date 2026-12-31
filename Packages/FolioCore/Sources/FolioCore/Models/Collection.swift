import Foundation
import SwiftData

/// A poetry collection in editable Draft state.
@Model
public final class Collection {
    public var id: UUID = UUID()
    public var title: String = ""
    public var subtitle: String = ""
    public var authorName: String = ""
    public var summary: String = ""
    public var versionLabel: String = "v1.0"
    public var ownershipRaw: String = CollectionOwnership.mine.rawValue
    public var sortOrder: Int = 0
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var coverStyleData: Data = Data()
    public var typesettingStyleData: Data = Data()

    @Relationship(deleteRule: .cascade, inverse: \CollectionItem.collection)
    public var items: [CollectionItem] = []

    @Relationship(deleteRule: .cascade, inverse: \Edition.collection)
    public var editions: [Edition] = []

    public init(
        id: UUID = UUID(),
        title: String = "",
        subtitle: String = "",
        authorName: String = "",
        summary: String = "",
        versionLabel: String = "v1.0",
        ownership: CollectionOwnership = .mine,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        coverStyle: CoverStyle = .default,
        typesettingStyle: TypesettingStyle = .default
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.authorName = authorName
        self.summary = summary
        self.versionLabel = versionLabel
        self.ownershipRaw = ownership.rawValue
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.coverStyleData = (try? JSONEncoder().encode(coverStyle)) ?? Data()
        self.typesettingStyleData = (try? JSONEncoder().encode(typesettingStyle)) ?? Data()
    }

    public var ownership: CollectionOwnership {
        get { CollectionOwnership(rawValue: ownershipRaw) ?? .mine }
        set { ownershipRaw = newValue.rawValue }
    }

    public var coverStyle: CoverStyle {
        get {
            (try? JSONDecoder().decode(CoverStyle.self, from: coverStyleData)) ?? .default
        }
        set {
            coverStyleData = (try? JSONEncoder().encode(newValue)) ?? Data()
            updatedAt = Date()
        }
    }

    public var typesettingStyle: TypesettingStyle {
        get {
            (try? JSONDecoder().decode(TypesettingStyle.self, from: typesettingStyleData)) ?? .default
        }
        set {
            typesettingStyleData = (try? JSONEncoder().encode(newValue)) ?? Data()
            updatedAt = Date()
        }
    }

    public var sortedItems: [CollectionItem] {
        items.sorted { $0.orderIndex < $1.orderIndex }
    }
}

/// Ordered content node inside a Collection.
@Model
public final class CollectionItem {
    public var id: UUID = UUID()
    public var orderIndex: Int = 0
    public var kindRaw: String = CollectionItemKind.poem.rawValue
    public var title: String = ""
    public var textContent: String = ""
    public var epigraphOverride: String = ""
    public var imageData: Data?
    public var typesettingOverrideData: Data?
    public var poem: Poem?
    public var collection: Collection?

    public init(
        id: UUID = UUID(),
        orderIndex: Int = 0,
        kind: CollectionItemKind,
        title: String = "",
        textContent: String = "",
        epigraphOverride: String = "",
        imageData: Data? = nil,
        typesettingOverride: TypesettingStyle? = nil,
        poem: Poem? = nil,
        collection: Collection? = nil
    ) {
        self.id = id
        self.orderIndex = orderIndex
        self.kindRaw = kind.rawValue
        self.title = title
        self.textContent = textContent
        self.epigraphOverride = epigraphOverride
        self.imageData = imageData
        self.typesettingOverrideData = typesettingOverride.flatMap { try? JSONEncoder().encode($0) }
        self.poem = poem
        self.collection = collection
    }

    public var kind: CollectionItemKind {
        get { CollectionItemKind(rawValue: kindRaw) ?? .poem }
        set { kindRaw = newValue.rawValue }
    }

    public var typesettingOverride: TypesettingStyle? {
        get {
            guard let data = typesettingOverrideData else { return nil }
            return try? JSONDecoder().decode(TypesettingStyle.self, from: data)
        }
        set {
            typesettingOverrideData = newValue.flatMap { try? JSONEncoder().encode($0) }
        }
    }
}
