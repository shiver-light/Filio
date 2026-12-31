import Foundation
import SwiftData

/// Auto-generated Table of Contents entry derived from a Collection's ordered nodes.
public struct TableOfContentsEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let itemId: UUID
    public let kind: CollectionItemKind
    public let title: String
    public let chapterNumber: Int?
    public let indentLevel: Int
    public let orderIndex: Int

    public init(
        itemId: UUID,
        kind: CollectionItemKind,
        title: String,
        chapterNumber: Int? = nil,
        indentLevel: Int = 0,
        orderIndex: Int
    ) {
        self.id = itemId
        self.itemId = itemId
        self.kind = kind
        self.title = title
        self.chapterNumber = chapterNumber
        self.indentLevel = indentLevel
        self.orderIndex = orderIndex
    }
}

/// Bookshelf sort options.
public enum CollectionSortOrder: String, CaseIterable, Identifiable, Sendable {
    case updatedAt
    case createdAt
    case custom

    public var id: String { rawValue }
}

/// Business logic for poetry collection management, content arrangement, and TOC generation.
public enum CollectionService {
    public static func sortCollections(_ collections: [Collection], by order: CollectionSortOrder) -> [Collection] {
        switch order {
        case .updatedAt:
            return collections.sorted { $0.updatedAt > $1.updatedAt }
        case .createdAt:
            return collections.sorted { $0.createdAt > $1.createdAt }
        case .custom:
            return collections.sorted {
                if $0.sortOrder == $1.sortOrder {
                    return $0.updatedAt > $1.updatedAt
                }
                return $0.sortOrder < $1.sortOrder
            }
        }
    }

    @MainActor
    public static func moveCollections(
        _ collections: [Collection],
        fromOffsets: IndexSet,
        toOffset: Int,
        in context: ModelContext
    ) {
        var ordered = sortCollections(collections, by: .custom)
        ordered.move(fromOffsets: fromOffsets, toOffset: toOffset)
        for (idx, col) in ordered.enumerated() {
            col.sortOrder = idx
        }
        try? context.save()
    }
    @discardableResult
    @MainActor
    public static func createCollection(
        title: String,
        subtitle: String = "",
        authorName: String = "",
        summary: String = "",
        ownership: CollectionOwnership = .mine,
        in context: ModelContext
    ) -> Collection {
        let collection = Collection(
            title: title,
            subtitle: subtitle,
            authorName: authorName,
            summary: summary,
            ownership: ownership
        )
        context.insert(collection)
        try? context.save()
        return collection
    }

    @MainActor
    public static func updateMetadata(
        for collection: Collection,
        title: String,
        subtitle: String,
        authorName: String,
        summary: String,
        in context: ModelContext
    ) {
        collection.title = title
        collection.subtitle = subtitle
        collection.authorName = authorName
        collection.summary = summary
        collection.updatedAt = Date()
        try? context.save()
    }

    /// Deep-copies a Collection and its ordered CollectionItems while referencing the same Poem manuscripts.
    @discardableResult
    @MainActor
    public static func duplicateCollection(
        _ source: Collection,
        copySuffix: String = " (Copy)",
        in context: ModelContext
    ) -> Collection {
        let copyTitle = source.title.isEmpty ? "" : source.title + copySuffix
        let copy = Collection(
            title: copyTitle,
            subtitle: source.subtitle,
            authorName: source.authorName,
            summary: source.summary,
            versionLabel: source.versionLabel,
            ownership: source.ownership,
            coverStyle: source.coverStyle,
            typesettingStyle: source.typesettingStyle
        )
        context.insert(copy)

        for (idx, item) in source.sortedItems.enumerated() {
            let clonedItem = CollectionItem(
                orderIndex: idx,
                kind: item.kind,
                title: item.title,
                textContent: item.textContent,
                epigraphOverride: item.epigraphOverride,
                imageData: item.imageData,
                typesettingOverride: item.typesettingOverride,
                poem: item.poem,
                collection: copy
            )
            context.insert(clonedItem)
            copy.items.append(clonedItem)
        }

        try? context.save()
        return copy
    }

    /// Deletes a Collection and its CollectionItems without deleting any Poem manuscripts.
    @MainActor
    public static func deleteCollection(
        _ collection: Collection,
        in context: ModelContext
    ) {
        context.delete(collection)
        try? context.save()
    }

    /// Batch-adds poems to the end of a collection, skipping poems already included.
    @discardableResult
    @MainActor
    public static func addPoems(
        _ poems: [Poem],
        to collection: Collection,
        in context: ModelContext
    ) -> Int {
        let existingPoemIDs = Set(collection.items.compactMap { $0.kind == .poem ? $0.poem?.id : nil })
        var nextOrder = (collection.items.map(\.orderIndex).max() ?? -1) + 1
        var addedCount = 0

        for poem in poems where !existingPoemIDs.contains(poem.id) {
            let item = CollectionItem(
                orderIndex: nextOrder,
                kind: .poem,
                title: poem.title,
                poem: poem,
                collection: collection
            )
            context.insert(item)
            collection.items.append(item)
            nextOrder += 1
            addedCount += 1
        }

        if addedCount > 0 {
            collection.updatedAt = Date()
            try? context.save()
        }
        return addedCount
    }

    /// Adds a structural or front/back-matter node (preface, chapter, dedication, imageInsert, blankPage, afterword).
    @discardableResult
    @MainActor
    public static func addNode(
        kind: CollectionItemKind,
        title: String = "",
        textContent: String = "",
        imageData: Data? = nil,
        to collection: Collection,
        in context: ModelContext
    ) -> CollectionItem {
        let nextOrder = (collection.items.map(\.orderIndex).max() ?? -1) + 1
        let item = CollectionItem(
            orderIndex: nextOrder,
            kind: kind,
            title: title,
            textContent: textContent,
            imageData: imageData,
            collection: collection
        )
        context.insert(item)
        collection.items.append(item)
        collection.updatedAt = Date()
        try? context.save()
        return item
    }

    @MainActor
    public static func updateNode(
        _ item: CollectionItem,
        title: String,
        textContent: String,
        imageData: Data? = nil,
        in context: ModelContext
    ) {
        item.title = title
        item.textContent = textContent
        if let imageData {
            item.imageData = imageData
        }
        item.collection?.updatedAt = Date()
        try? context.save()
    }

    /// Removes a node from a collection without deleting any referenced Poem manuscript.
    @MainActor
    public static func removeNode(
        _ item: CollectionItem,
        from collection: Collection,
        in context: ModelContext
    ) {
        collection.items.removeAll { $0.id == item.id }
        context.delete(item)
        reindex(collection)
        collection.updatedAt = Date()
        try? context.save()
    }

    /// Batch-removes multiple nodes from a collection without deleting any referenced Poem manuscripts.
    @MainActor
    public static func removeNodes(
        _ items: [CollectionItem],
        from collection: Collection,
        in context: ModelContext
    ) {
        let removeIDs = Set(items.map(\.id))
        collection.items.removeAll { removeIDs.contains($0.id) }
        for item in items {
            context.delete(item)
        }
        reindex(collection)
        collection.updatedAt = Date()
        try? context.save()
    }

    /// Batch-moves multiple non-chapter nodes into a target chapter (or top-level when nil).
    @MainActor
    public static func moveNodes(
        _ items: [CollectionItem],
        toChapter targetChapter: CollectionItem?,
        in collection: Collection,
        in context: ModelContext
    ) {
        for item in items where item.kind != .chapter {
            moveNode(item, toChapter: targetChapter, in: collection, in: context)
        }
    }

    /// Reorders nodes in a collection using SwiftUI List IndexSet semantics.
    @MainActor
    public static func moveNodes(
        in collection: Collection,
        fromOffsets: IndexSet,
        toOffset: Int,
        in context: ModelContext
    ) {
        var ordered = collection.sortedItems
        ordered.move(fromOffsets: fromOffsets, toOffset: toOffset)
        for (idx, item) in ordered.enumerated() {
            item.orderIndex = idx
        }
        collection.updatedAt = Date()
        try? context.save()
    }

    /// Moves a single non-chapter node into a target chapter (or to top-level before the first chapter when nil).
    @MainActor
    public static func moveNode(
        _ item: CollectionItem,
        toChapter targetChapter: CollectionItem?,
        in collection: Collection,
        in context: ModelContext
    ) {
        var ordered = collection.sortedItems
        guard let sourceIndex = ordered.firstIndex(where: { $0.id == item.id }) else { return }
        let moving = ordered.remove(at: sourceIndex)

        let destinationIndex: Int
        if let targetChapter,
           let chapterIdx = ordered.firstIndex(where: { $0.id == targetChapter.id }) {
            // Insert at the end of targetChapter's section (right before the next chapter or afterword).
            var scan = chapterIdx + 1
            while scan < ordered.count && ordered[scan].kind != .chapter && ordered[scan].kind != .afterword {
                scan += 1
            }
            destinationIndex = scan
        } else {
            // Top-level: place right before the first chapter (or at end if no chapters).
            destinationIndex = ordered.firstIndex(where: { $0.kind == .chapter }) ?? ordered.count
        }

        ordered.insert(moving, at: destinationIndex)
        for (idx, node) in ordered.enumerated() {
            node.orderIndex = idx
        }
        collection.updatedAt = Date()
        try? context.save()
    }

    /// Returns ordered chapter nodes in the collection.
    public static func chapters(in collection: Collection) -> [CollectionItem] {
        collection.sortedItems.filter { $0.kind == .chapter }
    }

    /// Generates Table of Contents entries reflecting live Poem titles and chapter hierarchy.
    public static func generateTableOfContents(
        for collection: Collection,
        untitledLabel: String,
        prefaceLabel: String,
        dedicationLabel: String,
        afterwordLabel: String
    ) -> [TableOfContentsEntry] {
        var entries: [TableOfContentsEntry] = []
        var chapterCount = 0
        var insideChapter = false

        for item in collection.sortedItems {
            switch item.kind {
            case .chapter:
                chapterCount += 1
                insideChapter = true
                let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? untitledLabel
                    : item.title
                entries.append(TableOfContentsEntry(
                    itemId: item.id,
                    kind: .chapter,
                    title: title,
                    chapterNumber: chapterCount,
                    indentLevel: 0,
                    orderIndex: item.orderIndex
                ))
            case .poem:
                let rawTitle = item.poem?.title ?? item.title
                let displayTitle = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? untitledLabel
                    : rawTitle
                entries.append(TableOfContentsEntry(
                    itemId: item.id,
                    kind: .poem,
                    title: displayTitle,
                    indentLevel: insideChapter ? 1 : 0,
                    orderIndex: item.orderIndex
                ))
            case .preface:
                let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? prefaceLabel
                    : item.title
                entries.append(TableOfContentsEntry(
                    itemId: item.id,
                    kind: .preface,
                    title: title,
                    indentLevel: 0,
                    orderIndex: item.orderIndex
                ))
            case .dedication:
                let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? dedicationLabel
                    : item.title
                entries.append(TableOfContentsEntry(
                    itemId: item.id,
                    kind: .dedication,
                    title: title,
                    indentLevel: 0,
                    orderIndex: item.orderIndex
                ))
            case .afterword:
                insideChapter = false
                let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? afterwordLabel
                    : item.title
                entries.append(TableOfContentsEntry(
                    itemId: item.id,
                    kind: .afterword,
                    title: title,
                    indentLevel: 0,
                    orderIndex: item.orderIndex
                ))
            case .titlePage, .imageInsert, .blankPage:
                break
            }
        }

        return entries
    }

    private static func reindex(_ collection: Collection) {
        let sorted = collection.sortedItems
        for (idx, item) in sorted.enumerated() {
            item.orderIndex = idx
        }
    }
}
