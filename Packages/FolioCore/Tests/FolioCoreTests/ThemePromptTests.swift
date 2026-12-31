import SwiftData
import XCTest
@testable import FolioCore

final class ThemePromptTests: XCTestCase {

    func testThemeLibraryHasOver1000UniqueThemesAcrossAllCategories() {
        let themes = ThemeLibrary.bundledChineseThemes
        XCTAssertGreaterThanOrEqual(themes.count, 1000)

        let uniqueTexts = Set(themes.map(\.text))
        XCTAssertEqual(uniqueTexts.count, themes.count, "ThemeLibrary must not contain duplicate texts")

        let coveredCategories = Set(themes.map(\.category))
        XCTAssertEqual(coveredCategories, Set(ThemeCategory.allCases), "All 11 theme categories must be covered")
        XCTAssertTrue(themes.allSatisfy { !$0.id.isEmpty && !$0.text.isEmpty && $0.language == "zh-Hans" })
    }

    func testThemeSelectionService100DrawsNoRepeatAndReshuffle() {
        let usageStore = InMemoryThemeUsageStore()
        let service = ThemeSelectionService(themes: ThemeLibrary.bundledChineseThemes, usageStore: usageStore)

        var drawnIDs: [String] = []
        for _ in 0..<100 {
            guard let theme = service.drawNext() else {
                XCTFail("Expected a theme")
                return
            }
            drawnIDs.append(theme.id)
        }
        XCTAssertEqual(Set(drawnIDs).count, 100, "100 consecutive draws in one session must not repeat")

        // Pool exhaustion + automatic reshuffle on a small 3-item pool
        let miniPool = [
            WritingTheme(id: "t1", category: .nature, text: "潮汐"),
            WritingTheme(id: "t2", category: .time, text: "黄昏"),
            WritingTheme(id: "t3", category: .place, text: "站台")
        ]
        let miniService = ThemeSelectionService(themes: miniPool, usageStore: usageStore)
        let firstRound = Set((0..<3).compactMap { _ in miniService.drawNext()?.id })
        XCTAssertEqual(firstRound.count, 3)
        let reshuffled = miniService.drawNext()
        XCTAssertNotNil(reshuffled)
    }

    @MainActor
    func testThemePersistenceSearchBackupEditionShowPromptAndDiskReopen() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storeURL = tempDir.appendingPathComponent("folio-theme-test.sqlite")
        let config = ModelConfiguration(schema: FolioModelContainer.schema, url: storeURL)
        let container1 = try ModelContainer(for: FolioModelContainer.schema, migrationPlan: FolioMigrationPlan.self, configurations: [config])
        let ctx1 = container1.mainContext

        let profile = AuthorProfile(penName: "林深", promptCreationEnabled: true)
        ctx1.insert(profile)

        let poem = Poem(
            title: "改写后的新标题",
            body: "  窗外的潮汐\n\n在夜里起伏",
            themeID: "zh-nature-0001",
            themeText: "潮汐",
            themeCategory: ThemeCategory.nature.rawValue,
            themeSelectedAt: Date()
        )
        ctx1.insert(poem)

        let collection = CollectionService.createCollection(title: "海边诗集", in: ctx1)
        _ = CollectionService.addPoems([poem], to: collection, in: ctx1)
        let edition = EditionService.finalizeEdition(from: collection, versionNumber: "v1.0", in: ctx1)
        try ctx1.save()

        // Search matches original themeText even after title changed
        let searchHits = PoemService.filterPoems([poem], filter: .all, query: "潮汐")
        XCTAssertEqual(searchHits.count, 1)
        XCTAssertEqual(poem.themeText, "潮汐")

        // Edition snapshot preserves theme metadata
        XCTAssertEqual(edition.snapshotItems.first?.themeText, "潮汐")

        // Pagination hides prompt by default (showThemePrompt == false) and shows it when enabled
        let pageSize = CGSize(width: 420, height: 595)
        let hiddenBook = PaginationEngine.paginate(input: PaginationBookInput(edition: edition), pageSize: pageSize)
        let hiddenHasPrompt = hiddenBook.pages.contains {
            if case .poem(let segs, _) = $0.kind {
                return segs.contains { ($0.epigraph ?? "").contains("命题：潮汐") }
            }
            return false
        }
        XCTAssertFalse(hiddenHasPrompt)

        var shownStyle = edition.typesettingStyle
        shownStyle.showThemePrompt = true
        let shownInput = PaginationBookInput(
            title: edition.collectionTitle,
            subtitle: edition.collectionSubtitle,
            authorName: edition.authorName,
            summary: edition.summary,
            coverStyle: edition.coverStyle,
            typesettingStyle: shownStyle,
            items: edition.snapshotItems
        )
        let shownBook = PaginationEngine.paginate(input: shownInput, pageSize: pageSize)
        let shownHasPrompt = shownBook.pages.contains {
            if case .poem(let segs, _) = $0.kind {
                return segs.contains { ($0.epigraph ?? "").contains("命题：潮汐") }
            }
            return false
        }
        XCTAssertTrue(shownHasPrompt)

        // Backup & restore into fresh in-memory container preserves promptCreationEnabled & theme metadata
        let backupData = try BackupService.exportBackupData(in: ctx1)
        let memContainer = try FolioModelContainer.makeContainer(inMemory: true)
        _ = try BackupService.restoreBackup(from: backupData, mode: .overwrite, in: memContainer.mainContext)
        let restoredPoems = try memContainer.mainContext.fetch(FetchDescriptor<Poem>())
        let restoredProfiles = try memContainer.mainContext.fetch(FetchDescriptor<AuthorProfile>())
        XCTAssertEqual(restoredPoems.first?.themeText, "潮汐")
        XCTAssertEqual(restoredProfiles.first?.promptCreationEnabled, true)

        // Reopen disk-backed container at same storeURL
        let container2 = try ModelContainer(for: FolioModelContainer.schema, migrationPlan: FolioMigrationPlan.self, configurations: [config])
        let reopenedPoems = try container2.mainContext.fetch(FetchDescriptor<Poem>())
        XCTAssertEqual(reopenedPoems.count, 1)
        XCTAssertEqual(reopenedPoems.first?.themeText, "潮汐")
    }
}
