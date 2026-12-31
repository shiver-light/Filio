import Foundation
import SwiftData

/// Versioned SwiftData schema V1.0 for Folio.
public enum FolioSchemaV1: VersionedSchema {
    public static var versionIdentifier = Schema.Version(1, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            AuthorProfile.self,
            Poem.self,
            PoemRevision.self,
            Collection.self,
            CollectionItem.self,
            Edition.self,
            GiftEdition.self,
            ReadingProgress.self,
            ExportRecord.self
        ]
    }
}

/// Non-destructive migration plan for Folio's SwiftData store.
public enum FolioMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] {
        [FolioSchemaV1.self]
    }

    public static var stages: [MigrationStage] {
        []
    }
}

/// Central SwiftData schema and container factory for Folio.
public enum FolioModelContainer {
    public static let schema = Schema(versionedSchema: FolioSchemaV1.self)

    /// Creates a ModelContainer using `FolioMigrationPlan`. Never deletes existing databases on failure.
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )
        return try ModelContainer(
            for: schema,
            migrationPlan: FolioMigrationPlan.self,
            configurations: [configuration]
        )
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
