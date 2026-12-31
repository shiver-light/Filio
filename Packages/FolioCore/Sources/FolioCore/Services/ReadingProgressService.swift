import Foundation
import SwiftData

/// Persists and restores ReadingProgress and ReaderPreferences independently of Collection publishing styles.
public enum ReadingProgressService {
    public static func targetKey(for collectionId: UUID) -> String {
        "collection:\(collectionId.uuidString)"
    }

    public static func targetKey(forEdition editionId: UUID) -> String {
        "edition:\(editionId.uuidString)"
    }

    @MainActor
    public static func loadProgress(for targetKey: String, in context: ModelContext) -> ReadingProgress? {
        let descriptor = FetchDescriptor<ReadingProgress>(
            predicate: #Predicate { $0.targetKey == targetKey }
        )
        return (try? context.fetch(descriptor))?.first
    }

    @MainActor
    public static func saveProgress(
        targetKey: String,
        currentPageIndex: Int,
        totalPages: Int,
        in context: ModelContext
    ) {
        if let existing = loadProgress(for: targetKey, in: context) {
            existing.currentPageIndex = currentPageIndex
            existing.totalPages = max(1, totalPages)
            existing.updatedAt = Date()
        } else {
            let progress = ReadingProgress(
                targetKey: targetKey,
                currentPageIndex: currentPageIndex,
                totalPages: max(1, totalPages)
            )
            context.insert(progress)
        }
        try? context.save()
    }
}
