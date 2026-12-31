import Foundation
import SwiftData

/// Business logic for creating immutable Editions, restoring drafts, and creating GiftEditions.
public enum EditionService {
    /// Suggests the next semantic version string based on existing editions of a collection.
    @MainActor
    public static func suggestedNextVersion(for collection: Collection) -> String {
        let count = collection.editions.count
        return "v\(count + 1).0"
    }

    /// Captures an immutable `Edition` snapshot from a `Collection` draft.
    @discardableResult
    @MainActor
    public static func finalizeEdition(
        from collection: Collection,
        versionNumber: String,
        in context: ModelContext
    ) -> Edition {
        let snapshots: [EditionItemSnapshot] = collection.sortedItems.enumerated().map { idx, item in
            if item.kind == .poem, let poem = item.poem {
                return EditionItemSnapshot(
                    id: item.id,
                    orderIndex: idx,
                    kind: .poem,
                    title: poem.title,
                    textContent: poem.body,
                    epigraph: poem.epigraph,
                    location: poem.location,
                    writtenAt: poem.writtenAt,
                    imageData: nil,
                    typesettingOverride: item.typesettingOverride,
                    themeID: poem.themeID,
                    themeText: poem.themeText,
                    themeCategory: poem.themeCategory,
                    themeSelectedAt: poem.themeSelectedAt
                )
            } else {
                return EditionItemSnapshot(
                    id: item.id,
                    orderIndex: idx,
                    kind: item.kind,
                    title: item.title,
                    textContent: item.textContent,
                    imageData: item.imageData,
                    typesettingOverride: item.typesettingOverride
                )
            }
        }

        let trimmedVersion = versionNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let edition = Edition(
            versionNumber: trimmedVersion.isEmpty ? suggestedNextVersion(for: collection) : trimmedVersion,
            finalizedAt: Date(),
            collectionTitle: collection.title,
            collectionSubtitle: collection.subtitle,
            authorName: collection.authorName,
            summary: collection.summary,
            coverStyle: collection.coverStyle,
            typesettingStyle: collection.typesettingStyle,
            snapshotItems: snapshots,
            collection: collection
        )
        context.insert(edition)
        collection.editions.append(edition)
        try? context.save()
        return edition
    }

    /// Creates a new editable `Collection` draft from an `Edition` snapshot without mutating the `Edition`.
    @discardableResult
    @MainActor
    public static func createDraft(
        from edition: Edition,
        draftSuffix: String = " (Draft)",
        in context: ModelContext
    ) -> Collection {
        let newTitle = edition.collectionTitle.isEmpty ? "" : "\(edition.collectionTitle) \(edition.versionNumber)\(draftSuffix)"
        let draft = Collection(
            title: newTitle,
            subtitle: edition.collectionSubtitle,
            authorName: edition.authorName,
            summary: edition.summary,
            versionLabel: edition.versionNumber,
            ownership: .mine,
            coverStyle: edition.coverStyle,
            typesettingStyle: edition.typesettingStyle
        )
        context.insert(draft)

        for (idx, snap) in edition.snapshotItems.enumerated() {
            var linkedPoem: Poem?
            if snap.kind == .poem {
                let poem = Poem(
                    title: snap.title,
                    body: snap.textContent,
                    epigraph: snap.epigraph,
                    location: snap.location,
                    writtenAt: snap.writtenAt ?? Date()
                )
                context.insert(poem)
                linkedPoem = poem
            }
            let item = CollectionItem(
                orderIndex: idx,
                kind: snap.kind,
                title: snap.title,
                textContent: snap.kind == .poem ? "" : snap.textContent,
                imageData: snap.imageData,
                typesettingOverride: snap.typesettingOverride,
                poem: linkedPoem,
                collection: draft
            )
            context.insert(item)
            draft.items.append(item)
        }

        try? context.save()
        return draft
    }

    @MainActor
    public static func deleteEdition(_ edition: Edition, in context: ModelContext) {
        edition.collection?.editions.removeAll { $0.id == edition.id }
        context.delete(edition)
        try? context.save()
    }

    /// Creates a personalized `GiftEdition` from an immutable `Edition` without modifying the `Edition`.
    @discardableResult
    @MainActor
    public static func createGiftEdition(
        for edition: Edition,
        recipientName: String,
        dedicationMessage: String,
        giftDate: Date = Date(),
        showGiftCode: Bool = true,
        in context: ModelContext
    ) -> GiftEdition {
        let year = Calendar.current.component(.year, from: giftDate)
        let shortToken = String(UUID().uuidString.prefix(6)).uppercased()
        let code = "FOLIO-\(year)-\(shortToken)"

        let gift = GiftEdition(
            giftCode: code,
            recipientName: recipientName,
            dedicationMessage: dedicationMessage,
            giftDate: giftDate,
            showGiftCode: showGiftCode,
            createdAt: Date(),
            edition: edition
        )
        context.insert(gift)
        edition.giftEditions.append(gift)
        try? context.save()
        return gift
    }

    /// Counts poem items captured in an Edition.
    public static func poemCount(in edition: Edition) -> Int {
        edition.snapshotItems.filter { $0.kind == .poem }.count
    }
}
