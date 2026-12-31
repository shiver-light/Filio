import Foundation
import CoreGraphics

/// Cached, background-capable facade over `PaginationEngine` for book-trim-accurate layout.
public final class BookLayoutEngine: @unchecked Sendable {
    public static let shared = BookLayoutEngine()

    private final class CachedLayoutBox: NSObject {
        let book: PaginatedBook
        init(book: PaginatedBook) { self.book = book }
    }

    private let cache = NSCache<NSString, CachedLayoutBox>()

    public init(countLimit: Int = 24) {
        cache.countLimit = countLimit
    }

    /// Computes or returns a cached `PaginatedBook` using the book's fixed `BookTrimSize`.
    public func layout(
        input: PaginationBookInput,
        pageSize: CGSize? = nil,
        readerPreferences: ReaderPreferences = .default,
        labels: PaginationLabels = PaginationLabels()
    ) -> PaginatedBook {
        let targetSize = pageSize ?? input.typesettingStyle.bookTrimSize.pointSize
        let key = makeCacheKey(input: input, pageSize: targetSize, readerPreferences: readerPreferences, labels: labels) as NSString
        if let cached = cache.object(forKey: key) {
            return cached.book
        }

        let computed = PaginationEngine.paginate(
            input: input,
            pageSize: targetSize,
            readerPreferences: readerPreferences,
            labels: labels
        )
        cache.setObject(CachedLayoutBox(book: computed), forKey: key)
        return computed
    }

    /// Performs layout off the main thread to avoid blocking UI during large collection pagination.
    public func layoutAsync(
        input: PaginationBookInput,
        pageSize: CGSize? = nil,
        readerPreferences: ReaderPreferences = .default,
        labels: PaginationLabels = PaginationLabels()
    ) async -> PaginatedBook {
        let targetSize = pageSize ?? input.typesettingStyle.bookTrimSize.pointSize
        let key = makeCacheKey(input: input, pageSize: targetSize, readerPreferences: readerPreferences, labels: labels) as NSString
        if let cached = cache.object(forKey: key) {
            return cached.book
        }

        return await Task.detached(priority: .userInitiated) { [weak self] in
            let computed = PaginationEngine.paginate(
                input: input,
                pageSize: targetSize,
                readerPreferences: readerPreferences,
                labels: labels
            )
            self?.cache.setObject(CachedLayoutBox(book: computed), forKey: key)
            return computed
        }.value
    }

    public func invalidateCache() {
        cache.removeAllObjects()
    }

    private func makeCacheKey(
        input: PaginationBookInput,
        pageSize: CGSize,
        readerPreferences: ReaderPreferences,
        labels: PaginationLabels
    ) -> String {
        var hasher = Hasher()
        hasher.combine(input.title)
        hasher.combine(input.subtitle)
        hasher.combine(input.authorName)
        hasher.combine(input.summary)
        hasher.combine(input.coverStyle.backCoverNote)
        hasher.combine(Int(pageSize.width.rounded()))
        hasher.combine(Int(pageSize.height.rounded()))
        hasher.combine(readerPreferences.fontScale)
        hasher.combine(labels.untitled)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let styleData = try? encoder.encode(input.typesettingStyle) {
            hasher.combine(styleData)
        }
        for item in input.items {
            hasher.combine(item.id)
            hasher.combine(item.orderIndex)
            hasher.combine(item.kind.rawValue)
            hasher.combine(item.title)
            hasher.combine(item.textContent)
            hasher.combine(item.epigraph)
            if let overrideData = item.typesettingOverride.flatMap({ try? encoder.encode($0) }) {
                hasher.combine(overrideData)
            }
        }
        return String(hasher.finalize())
    }
}
