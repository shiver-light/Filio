import Foundation
import SwiftData

/// Central SwiftData schema and container factory for Folio.
public enum FolioModelContainer {
    public static let schema = Schema([
        AuthorProfile.self,
        Poem.self,
        PoemRevision.self,
        Collection.self,
        CollectionItem.self,
        Edition.self,
        GiftEdition.self,
        ReadingProgress.self,
        ExportRecord.self
    ])

    /// Creates a ModelContainer. Set `inMemory: true` for unit tests and SwiftUI previews.
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    /// Ensures there is always one AuthorProfile record in the context.
    @MainActor
    public static func ensureAuthorProfile(in context: ModelContext) -> AuthorProfile {
        let descriptor = FetchDescriptor<AuthorProfile>()
        if let existing = (try? context.fetch(descriptor))?.first {
            return existing
        }
        let profile = AuthorProfile()
        context.insert(profile)
        try? context.save()
        return profile
    }
}
