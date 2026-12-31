import Foundation
import SwiftData

/// Independent poetry manuscript entity. Never owned by or deleted with a Collection.
@Model
public final class Poem {
    public var id: UUID = UUID()
    public var title: String = ""
    public var body: String = ""
    public var epigraph: String = ""
    public var location: String = ""
    public var writtenAt: Date = Date()
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()

    // Optional prompted-creation snapshot metadata (preserved even if title or ThemeLibrary changes)
    public var themeID: String?
    public var themeText: String?
    public var themeCategory: String?
    public var themeSelectedAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \PoemRevision.poem)
    public var revisions: [PoemRevision] = []

    @Relationship(deleteRule: .nullify, inverse: \CollectionItem.poem)
    public var collectionItems: [CollectionItem] = []

    public init(
        id: UUID = UUID(),
        title: String = "",
        body: String = "",
        epigraph: String = "",
        location: String = "",
        writtenAt: Date = Date(),
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        themeID: String? = nil,
        themeText: String? = nil,
        themeCategory: String? = nil,
        themeSelectedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.epigraph = epigraph
        self.location = location
        self.writtenAt = writtenAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.themeID = themeID
        self.themeText = themeText
        self.themeCategory = themeCategory
        self.themeSelectedAt = themeSelectedAt
    }

    public var hasThemePrompt: Bool {
        !(themeText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// True when the poem has no non-whitespace title.
    public var isUntitled: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Character count excluding newline characters, preserving spaces within lines or full count.
    public var characterCount: Int {
        body.filter { !$0.isNewline }.count
    }

    /// Line count preserving blank lines.
    public var lineCount: Int {
        if body.isEmpty { return 0 }
        return body.components(separatedBy: .newlines).count
    }

    /// Unique collections that currently reference this poem.
    public var collections: [Collection] {
        var seen = Set<UUID>()
        var result: [Collection] = []
        for item in collectionItems {
            if let collection = item.collection, !seen.contains(collection.id) {
                seen.insert(collection.id)
                result.append(collection)
            }
        }
        return result.sorted { $0.updatedAt > $1.updatedAt }
    }

    public var isCollected: Bool {
        !collections.isEmpty
    }

    /// Returns a brief excerpt preserving original line breaks and indentation.
    public func excerpt(maxLines: Int = 2) -> String {
        guard !body.isEmpty else { return "" }
        let lines = body.components(separatedBy: .newlines)
        // Skip leading completely empty lines only for list preview readability, while keeping internal spacing.
        let nonEmptyStart = lines.drop(while: { $0.trimmingCharacters(in: .whitespaces).isEmpty })
        let slice = Array((nonEmptyStart.isEmpty ? lines[...] : nonEmptyStart).prefix(maxLines))
        return slice.joined(separator: "\n")
    }

    /// Sorted revisions newest first.
    public var sortedRevisions: [PoemRevision] {
        revisions.sorted { $0.createdAt > $1.createdAt }
    }
}

@Model
public final class PoemRevision {
    public var id: UUID = UUID()
    public var title: String = ""
    public var body: String = ""
    public var epigraph: String = ""
    public var location: String = ""
    public var createdAt: Date = Date()
    public var note: String = ""
    public var poem: Poem?

    public init(
        id: UUID = UUID(),
        title: String,
        body: String,
        epigraph: String = "",
        location: String = "",
        createdAt: Date = Date(),
        note: String = "",
        poem: Poem? = nil
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.epigraph = epigraph
        self.location = location
        self.createdAt = createdAt
        self.note = note
        self.poem = poem
    }
}
