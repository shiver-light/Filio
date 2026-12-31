import Foundation
import SwiftData

// MARK: - Batch Record & Store

public struct PoemImportBatchRecord: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let importedAt: Date
    public let sourceLabel: String
    public let importedCount: Int
    public let skippedDuplicateCount: Int
    public let targetCollectionId: UUID?
    public let poemIDs: [UUID]

    public init(
        id: UUID = UUID(),
        importedAt: Date = Date(),
        sourceLabel: String,
        importedCount: Int,
        skippedDuplicateCount: Int,
        targetCollectionId: UUID? = nil,
        poemIDs: [UUID]
    ) {
        self.id = id
        self.importedAt = importedAt
        self.sourceLabel = sourceLabel
        self.importedCount = importedCount
        self.skippedDuplicateCount = skippedDuplicateCount
        self.targetCollectionId = targetCollectionId
        self.poemIDs = poemIDs
    }
}

public protocol PoemImportBatchStoring: Sendable {
    func loadBatches() -> [PoemImportBatchRecord]
    func saveBatch(_ batch: PoemImportBatchRecord)
    func removeBatch(id: UUID)
}

public final class UserDefaultsImportBatchStore: PoemImportBatchStoring, @unchecked Sendable {
    private let key = "com.folio.import.batches.v1"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func loadBatches() -> [PoemImportBatchRecord] {
        guard let data = defaults.data(forKey: key) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([PoemImportBatchRecord].self, from: data)) ?? []
    }

    public func saveBatch(_ batch: PoemImportBatchRecord) {
        var all = loadBatches()
        all.insert(batch, at: 0)
        // Keep last 50 batches
        if all.count > 50 { all = Array(all.prefix(50)) }
        persist(all)
    }

    public func removeBatch(id: UUID) {
        let filtered = loadBatches().filter { $0.id != id }
        persist(filtered)
    }

    private func persist(_ batches: [PoemImportBatchRecord]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(batches) {
            defaults.set(data, forKey: key)
        }
    }
}

public final class InMemoryImportBatchStore: PoemImportBatchStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var batches: [PoemImportBatchRecord] = []

    public init() {}

    public func loadBatches() -> [PoemImportBatchRecord] {
        lock.lock()
        defer { lock.unlock() }
        return batches
    }

    public func saveBatch(_ batch: PoemImportBatchRecord) {
        lock.lock()
        defer { lock.unlock() }
        batches.insert(batch, at: 0)
    }

    public func removeBatch(id: UUID) {
        lock.lock()
        defer { lock.unlock() }
        batches.removeAll { $0.id == id }
    }
}

// MARK: - Duplicate Detection & Transactional Batch Import

public enum PoemImportService {

    /// Marks duplicates in `candidates` by comparing `(title, body)` against existing `poems`.
    /// Duplicates are unselected by default (`isSelected = false`), while remaining visible for manual override.
    public static func markDuplicates(
        in candidates: [ImportedPoemCandidate],
        existingPoems: [Poem]
    ) -> [ImportedPoemCandidate] {
        struct Key: Hashable {
            let title: String
            let body: String
        }
        let existingKeys = Set(existingPoems.map { Key(title: $0.title, body: $0.body) })

        return candidates.map { candidate in
            var copy = candidate
            let isDup = existingKeys.contains(Key(title: candidate.title, body: candidate.body))
            copy.isDuplicate = isDup
            if isDup {
                copy.isSelected = false
            }
            return copy
        }
    }

    /// Commits selected candidates in a single SwiftData transaction, optionally adding them to `targetCollection`
    /// while preserving their import order. Rolls back cleanly if persistence fails.
    @MainActor
    public static func commitImport(
        candidates: [ImportedPoemCandidate],
        sourceLabel: String,
        targetCollection: Collection? = nil,
        batchWrittenAt: Date? = nil,
        batchEpigraph: String? = nil,
        in context: ModelContext,
        batchStore: PoemImportBatchStoring = UserDefaultsImportBatchStore()
    ) throws -> PoemImportBatchRecord {
        let selected = candidates
            .sorted { $0.orderIndex < $1.orderIndex }
            .filter { $0.isSelected }

        guard !selected.isEmpty else {
            throw PoemImportError.noSelectedPoems
        }

        let skippedDuplicates = candidates.filter { $0.isDuplicate && !$0.isSelected }.count
        let now = Date()
        var createdPoems: [Poem] = []

        do {
            // Preserve order in descending updatedAt / ascending creation order by staggering milliseconds
            for (idx, item) in selected.enumerated() {
                let ts = now.addingTimeInterval(Double(idx) * 0.001)
                let poem = Poem(
                    title: item.title,
                    body: item.body,
                    epigraph: (item.epigraph.isEmpty ? (batchEpigraph ?? "") : item.epigraph),
                    writtenAt: item.writtenAt ?? batchWrittenAt ?? now,
                    createdAt: ts,
                    updatedAt: ts
                )
                context.insert(poem)
                createdPoems.append(poem)
            }

            if let targetCollection {
                _ = CollectionService.addPoems(createdPoems, to: targetCollection, in: context)
            }

            try context.save()
        } catch {
            // Roll back inserted poems on failure so no partial batch remains
            for poem in createdPoems {
                context.delete(poem)
            }
            throw error
        }

        let batch = PoemImportBatchRecord(
            importedAt: now,
            sourceLabel: sourceLabel,
            importedCount: createdPoems.count,
            skippedDuplicateCount: skippedDuplicates,
            targetCollectionId: targetCollection?.id,
            poemIDs: createdPoems.map { $0.id }
        )
        batchStore.saveBatch(batch)
        return batch
    }

    /// Undoes an entire import batch by deleting all `Poem` records belonging to `batch`,
    /// cleaning up any referencing `CollectionItem` rows, and removing the batch record.
    @MainActor
    public static func undoBatch(
        _ batch: PoemImportBatchRecord,
        in context: ModelContext,
        batchStore: PoemImportBatchStoring = UserDefaultsImportBatchStore()
    ) throws -> Int {
        let targetIDs = Set(batch.poemIDs)
        let allPoems = try context.fetch(FetchDescriptor<Poem>())
        let toDelete = allPoems.filter { targetIDs.contains($0.id) }
        if !toDelete.isEmpty {
            PoemService.deletePoems(toDelete, in: context)
        }
        batchStore.removeBatch(id: batch.id)
        return toDelete.count
    }
}
