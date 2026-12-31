import Foundation
import SwiftData

/// Manuscript filter options.
public enum PoemFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case uncollected
    case collected

    public var id: String { rawValue }
}

/// Manuscript sort options.
public enum PoemSortOrder: String, CaseIterable, Identifiable, Sendable {
    case updatedAt
    case createdAt
    case title

    public var id: String { rawValue }

    /// Default sort direction for each sort basis (newest-first for dates, ascending for titles).
    public var defaultDirection: PoemSortDirection {
        switch self {
        case .updatedAt, .createdAt: return .descending
        case .title: return .ascending
        }
    }
}

/// Direction for sorting manuscripts.
public enum PoemSortDirection: String, CaseIterable, Identifiable, Sendable {
    case descending
    case ascending

    public var id: String { rawValue }
}

/// Line-level diff entry comparing a historical revision against the current manuscript.
public struct RevisionDiffLine: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case unchanged
        case added
        case removed
    }

    public let id: Int
    public let kind: Kind
    public let text: String

    public init(id: Int, kind: Kind, text: String) {
        self.id = id
        self.kind = kind
        self.text = text
    }
}

/// Business logic for manuscript filtering, revision history, and collection linking.
public enum PoemService {
    /// Filters poems by collection status and search query (title, body, epigraph, location).
    public static func filterPoems(
        _ poems: [Poem],
        filter: PoemFilter,
        query: String
    ) -> [Poem] {
        let byStatus: [Poem]
        switch filter {
        case .all:
            byStatus = poems
        case .uncollected:
            byStatus = poems.filter { !$0.isCollected }
        case .collected:
            byStatus = poems.filter { $0.isCollected }
        }

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return byStatus }

        let lowered = trimmed.lowercased()
        return byStatus.filter { poem in
            poem.title.lowercased().contains(lowered) ||
            poem.body.lowercased().contains(lowered) ||
            poem.epigraph.lowercased().contains(lowered) ||
            poem.location.lowercased().contains(lowered) ||
            (poem.themeText?.lowercased().contains(lowered) ?? false)
        }
    }

    /// Sorts poems by updatedAt, createdAt, or title using the order's default direction.
    public static func sortPoems(_ poems: [Poem], by order: PoemSortOrder) -> [Poem] {
        sortPoems(poems, by: order, direction: order.defaultDirection)
    }

    /// Sorts poems by updatedAt, createdAt, or title with explicit direction and deterministic tie-breakers.
    public static func sortPoems(
        _ poems: [Poem],
        by order: PoemSortOrder,
        direction: PoemSortDirection
    ) -> [Poem] {
        let dir = direction
        return poems.sorted { lhs, rhs in
            switch order {
            case .updatedAt:
                if lhs.updatedAt != rhs.updatedAt {
                    return dir == .descending ? (lhs.updatedAt > rhs.updatedAt) : (lhs.updatedAt < rhs.updatedAt)
                }
                if lhs.createdAt != rhs.createdAt {
                    return dir == .descending ? (lhs.createdAt > rhs.createdAt) : (lhs.createdAt < rhs.createdAt)
                }
                return lhs.id.uuidString < rhs.id.uuidString

            case .createdAt:
                if lhs.createdAt != rhs.createdAt {
                    return dir == .descending ? (lhs.createdAt > rhs.createdAt) : (lhs.createdAt < rhs.createdAt)
                }
                if lhs.updatedAt != rhs.updatedAt {
                    return dir == .descending ? (lhs.updatedAt > rhs.updatedAt) : (lhs.updatedAt < rhs.updatedAt)
                }
                return lhs.id.uuidString < rhs.id.uuidString

            case .title:
                let cmp = lhs.title.localizedStandardCompare(rhs.title)
                if cmp != .orderedSame {
                    return dir == .ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
                if lhs.updatedAt != rhs.updatedAt {
                    return lhs.updatedAt > rhs.updatedAt
                }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        }
    }

    /// Records a new PoemRevision if content differs from the latest revision (or if no revision exists).
    /// Returns true if a new revision was created.
    @discardableResult
    @MainActor
    public static func recordRevisionIfNeeded(
        for poem: Poem,
        note: String = "",
        minimumInterval: TimeInterval = 30,
        force: Bool = false,
        in context: ModelContext
    ) -> Bool {
        let hasContent = !poem.title.isEmpty || !poem.body.isEmpty || !poem.epigraph.isEmpty
        guard hasContent else { return false }

        if let latest = poem.sortedRevisions.first {
            let identical = latest.title == poem.title &&
                latest.body == poem.body &&
                latest.epigraph == poem.epigraph &&
                latest.location == poem.location
            if identical { return false }

            if !force && Date().timeIntervalSince(latest.createdAt) < minimumInterval {
                return false
            }
        }

        let revision = PoemRevision(
            title: poem.title,
            body: poem.body,
            epigraph: poem.epigraph,
            location: poem.location,
            createdAt: Date(),
            note: note,
            poem: poem
        )
        context.insert(revision)
        poem.revisions.append(revision)
        try? context.save()
        return true
    }

    /// Restores a poem to the state captured in `revision`, saving the current state as a safety snapshot first.
    @MainActor
    public static func restoreRevision(
        _ revision: PoemRevision,
        to poem: Poem,
        backupNote: String = "restore_backup",
        in context: ModelContext
    ) {
        recordRevisionIfNeeded(for: poem, note: backupNote, force: true, in: context)
        poem.title = revision.title
        poem.body = revision.body
        poem.epigraph = revision.epigraph
        poem.location = revision.location
        poem.updatedAt = Date()
        try? context.save()
    }

    /// Links a poem to a collection if not already included. Returns true if a new link was added.
    @discardableResult
    @MainActor
    public static func addPoem(
        _ poem: Poem,
        to collection: Collection,
        in context: ModelContext
    ) -> Bool {
        let alreadyIncluded = collection.items.contains { $0.kind == .poem && $0.poem?.id == poem.id }
        guard !alreadyIncluded else { return false }

        let nextOrder = (collection.items.map(\.orderIndex).max() ?? -1) + 1
        let item = CollectionItem(
            orderIndex: nextOrder,
            kind: .poem,
            title: poem.title,
            poem: poem,
            collection: collection
        )
        context.insert(item)
        collection.items.append(item)
        collection.updatedAt = Date()
        try? context.save()
        return true
    }

    /// Removes a poem reference from a collection without deleting the original Poem manuscript.
    @MainActor
    public static func removePoem(
        _ poem: Poem,
        from collection: Collection,
        in context: ModelContext
    ) {
        let matching = collection.items.filter { $0.kind == .poem && $0.poem?.id == poem.id }
        for item in matching {
            collection.items.removeAll { $0.id == item.id }
            context.delete(item)
        }
        collection.updatedAt = Date()
        try? context.save()
    }

    /// Deletes a poem manuscript and cleanly removes any CollectionItem references from collections.
    @MainActor
    public static func deletePoem(
        _ poem: Poem,
        in context: ModelContext
    ) {
        let itemsToRemove = poem.collectionItems
        var affectedCollections: [Collection] = []
        for item in itemsToRemove {
            if let collection = item.collection {
                collection.items.removeAll { $0.id == item.id }
                if !affectedCollections.contains(where: { $0.id == collection.id }) {
                    affectedCollections.append(collection)
                }
            }
            context.delete(item)
        }
        for collection in affectedCollections {
            let sorted = collection.sortedItems
            for (idx, node) in sorted.enumerated() {
                node.orderIndex = idx
            }
            collection.updatedAt = Date()
        }
        context.delete(poem)
        try? context.save()
    }

    /// Batch-deletes multiple poem manuscripts and cleans up all CollectionItem references.
    @MainActor
    public static func deletePoems(_ poems: [Poem], in context: ModelContext) {
        for poem in poems {
            deletePoem(poem, in: context)
        }
    }

    /// Creates a new Collection draft.
    @MainActor
    public static func createCollection(
        title: String,
        subtitle: String = "",
        authorName: String = "",
        in context: ModelContext
    ) -> Collection {
        let collection = Collection(
            title: title,
            subtitle: subtitle,
            authorName: authorName
        )
        context.insert(collection)
        try? context.save()
        return collection
    }

    /// Computes a line-by-line diff from `oldText` (revision) to `newText` (current manuscript) using `CollectionDifference`.
    public static func computeLineDiff(from oldText: String, to newText: String) -> [RevisionDiffLine] {
        let oldLines = oldText.components(separatedBy: .newlines)
        let newLines = newText.components(separatedBy: .newlines)
        let diff = newLines.difference(from: oldLines)

        var removedOffsets = Set<Int>()
        var insertedOffsets = Set<Int>()
        for change in diff {
            switch change {
            case .remove(let offset, _, _):
                removedOffsets.insert(offset)
            case .insert(let offset, _, _):
                insertedOffsets.insert(offset)
            }
        }

        var result: [RevisionDiffLine] = []
        var nextID = 0
        for (idx, line) in oldLines.enumerated() where removedOffsets.contains(idx) {
            result.append(RevisionDiffLine(id: nextID, kind: .removed, text: line))
            nextID += 1
        }
        for (idx, line) in newLines.enumerated() {
            let kind: RevisionDiffLine.Kind = insertedOffsets.contains(idx) ? .added : .unchanged
            result.append(RevisionDiffLine(id: nextID, kind: kind, text: line))
            nextID += 1
        }
        return result
    }
}
