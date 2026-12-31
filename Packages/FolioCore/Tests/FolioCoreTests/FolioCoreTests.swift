import XCTest
import SwiftData
import PDFKit
@testable import FolioCore

@MainActor
final class FolioCoreTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUp() async throws {
        container = try FolioModelContainer.makeContainer(inMemory: true)
        context = container.mainContext
    }

    override func tearDown() async throws {
        container = nil
        context = nil
    }

    func testPoemPreservesWhitespaceNewlinesAndIndentation() throws {
        let originalBody = "  第一行缩进\n\n    第三行四空格\n\t制表符缩进\n"
        let poem = Poem(title: "", body: originalBody)
        context.insert(poem)
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<Poem>())
        XCTAssertEqual(fetched.count, 1)
        XCTAssertTrue(fetched[0].isUntitled)
        XCTAssertEqual(fetched[0].body, originalBody)
        XCTAssertEqual(fetched[0].lineCount, 5)
    }

    func testFilterAndSearchPoems() throws {
        let poem1 = Poem(title: "冬夜", body: "雪落在窗台", epigraph: "致友人", location: "杭州")
        let poem2 = Poem(title: "", body: "无题的夏风", location: "京都")
        let collection = PoemService.createCollection(title: "四季集", in: context)
        context.insert(poem1)
        context.insert(poem2)
        PoemService.addPoem(poem1, to: collection, in: context)

        let all = [poem1, poem2]
        XCTAssertEqual(PoemService.filterPoems(all, filter: .all, query: "").count, 2)
        XCTAssertEqual(PoemService.filterPoems(all, filter: .collected, query: "").map(\.id), [poem1.id])
        XCTAssertEqual(PoemService.filterPoems(all, filter: .uncollected, query: "").map(\.id), [poem2.id])

        // Search by epigraph and location
        XCTAssertEqual(PoemService.filterPoems(all, filter: .all, query: "致友人").map(\.id), [poem1.id])
        XCTAssertEqual(PoemService.filterPoems(all, filter: .all, query: "京都").map(\.id), [poem2.id])
    }

    func testPoemRevisionCreateAndRestore() throws {
        let poem = Poem(title: "初稿", body: "第一版正文")
        context.insert(poem)
        try context.save()

        let created = PoemService.recordRevisionIfNeeded(for: poem, note: "v1", force: true, in: context)
        XCTAssertTrue(created)
        XCTAssertEqual(poem.revisions.count, 1)

        // Duplicate content should not create a redundant revision
        let duplicate = PoemService.recordRevisionIfNeeded(for: poem, note: "dup", force: true, in: context)
        XCTAssertFalse(duplicate)

        // Modify poem and restore to v1
        poem.title = "修改稿"
        poem.body = "第二版正文"
        try context.save()

        let v1Revision = try XCTUnwrap(poem.sortedRevisions.first)
        PoemService.restoreRevision(v1Revision, to: poem, backupNote: "backup", in: context)

        XCTAssertEqual(poem.title, "初稿")
        XCTAssertEqual(poem.body, "第一版正文")
        // Backup of "修改稿" was created before restoring
        XCTAssertEqual(poem.revisions.count, 2)
    }

    func testRemovingPoemFromCollectionPreservesOriginalPoem() throws {
        let poem = Poem(title: "独立手稿", body: "不依附于任何诗集")
        context.insert(poem)
        let col1 = PoemService.createCollection(title: "诗集甲", in: context)
        let col2 = PoemService.createCollection(title: "诗集乙", in: context)

        PoemService.addPoem(poem, to: col1, in: context)
        PoemService.addPoem(poem, to: col2, in: context)
        XCTAssertEqual(poem.collections.count, 2)

        PoemService.removePoem(poem, from: col1, in: context)
        XCTAssertEqual(poem.collections.count, 1)
        XCTAssertEqual(poem.collections.first?.id, col2.id)

        // Deleting collection must not delete the Poem manuscript
        context.delete(col2)
        try context.save()

        let remainingPoems = try context.fetch(FetchDescriptor<Poem>())
        XCTAssertEqual(remainingPoems.count, 1)
        XCTAssertEqual(remainingPoems.first?.id, poem.id)
    }

    func testAuthorProfileSingletonCreation() throws {
        let p1 = FolioModelContainer.ensureAuthorProfile(in: context)
        p1.penName = "顾城"
        p1.defaultFontStyle = .kaiti
        try context.save()

        let p2 = FolioModelContainer.ensureAuthorProfile(in: context)
        XCTAssertEqual(p1.id, p2.id)
        XCTAssertEqual(p2.penName, "顾城")
        XCTAssertEqual(p2.defaultFontStyle, .kaiti)
    }

    // MARK: - Phase 2 Tests

    func testCollectionFullArrangementReorderMoveChapterAndTOC() throws {
        let p1 = Poem(title: "春雨", body: "细雨落在瓦檐")
        let p2 = Poem(title: "夏蝉", body: "午后的树梢")
        let p3 = Poem(title: "秋叶", body: "风吹过石阶")
        context.insert(p1)
        context.insert(p2)
        context.insert(p3)

        let col1 = CollectionService.createCollection(title: "四季诗集", subtitle: "第一辑", authorName: "林默", in: context)
        let col2 = CollectionService.createCollection(title: "精选集", authorName: "林默", in: context)

        // Same poem added to two collections
        let added1 = CollectionService.addPoems([p1, p2], to: col1, in: context)
        let added2 = CollectionService.addPoems([p1, p3], to: col2, in: context)
        XCTAssertEqual(added1, 2)
        XCTAssertEqual(added2, 2)
        XCTAssertEqual(p1.collections.count, 2)

        // Add preface, chapters, blankPage, afterword
        let preface = CollectionService.addNode(kind: .preface, title: "自序", textContent: "写于岁末", to: col1, in: context)
        let ch1 = CollectionService.addNode(kind: .chapter, title: "春之卷", to: col1, in: context)
        let ch2 = CollectionService.addNode(kind: .chapter, title: "夏之卷", to: col1, in: context)
        CollectionService.addNode(kind: .blankPage, to: col1, in: context)
        let afterword = CollectionService.addNode(kind: .afterword, title: "后记", textContent: "感谢阅读", to: col1, in: context)

        // Reorder: move preface to index 0
        let sortedBefore = col1.sortedItems
        let prefaceIdx = try XCTUnwrap(sortedBefore.firstIndex(where: { $0.id == preface.id }))
        CollectionService.moveNodes(in: col1, fromOffsets: IndexSet(integer: prefaceIdx), toOffset: 0, in: context)
        XCTAssertEqual(col1.sortedItems.first?.id, preface.id)

        // Move p1 into ch1, and p2 into ch2
        let p1Node = try XCTUnwrap(col1.sortedItems.first(where: { $0.poem?.id == p1.id }))
        let p2Node = try XCTUnwrap(col1.sortedItems.first(where: { $0.poem?.id == p2.id }))
        CollectionService.moveNode(p1Node, toChapter: ch1, in: col1, in: context)
        CollectionService.moveNode(p2Node, toChapter: ch2, in: col1, in: context)

        // Generate TOC
        let toc = CollectionService.generateTableOfContents(
            for: col1,
            untitledLabel: "无题",
            prefaceLabel: "序言",
            dedicationLabel: "题赠",
            afterwordLabel: "后记"
        )
        // Expected TOC: Preface, Ch1, p1 (indent 1), Ch2, p2 (indent 1), Afterword (blankPage excluded)
        XCTAssertEqual(toc.map(\.kind), [.preface, .chapter, .poem, .chapter, .poem, .afterword])
        XCTAssertEqual(toc[1].chapterNumber, 1)
        XCTAssertEqual(toc[2].indentLevel, 1)
        XCTAssertEqual(toc[3].chapterNumber, 2)
        XCTAssertEqual(toc[4].indentLevel, 1)
        XCTAssertEqual(toc[5].title, afterword.title)

        // Live sync: editing original Poem updates TOC title automatically
        p1.title = "春雨（修订）"
        try context.save()
        let updatedToc = CollectionService.generateTableOfContents(
            for: col1,
            untitledLabel: "无题",
            prefaceLabel: "序言",
            dedicationLabel: "题赠",
            afterwordLabel: "后记"
        )
        XCTAssertEqual(updatedToc[2].title, "春雨（修订）")
    }

    func testDuplicateCollectionAndDeletePoemCleanup() throws {
        let poem = Poem(title: "夜航", body: "灯火在远岸")
        context.insert(poem)
        let col = CollectionService.createCollection(title: "夜行集", in: context)
        CollectionService.addPoems([poem], to: col, in: context)

        let copy = CollectionService.duplicateCollection(col, copySuffix: "（副本）", in: context)
        XCTAssertEqual(copy.title, "夜行集（副本）")
        XCTAssertEqual(copy.sortedItems.count, 1)
        XCTAssertEqual(copy.sortedItems.first?.poem?.id, poem.id)

        // Original poem now referenced by 2 collections
        XCTAssertEqual(poem.collections.count, 2)

        // Deleting poem cleans up CollectionItems in both collections
        PoemService.deletePoem(poem, in: context)
        XCTAssertTrue(col.items.isEmpty)
        XCTAssertTrue(copy.items.isEmpty)
    }

    // MARK: - Phase 3 Tests

    func testPaginationPreservesAllCharactersAndIndentationForLongPoem() throws {
        let stanzas = (1...24).map { idx in
            "  第\(idx)节  Line \(idx) with English & 中文混排\n    缩进四格的诗句\n"
        }.joined(separator: "\n")

        let poem = Poem(title: "长诗测试", body: stanzas)
        context.insert(poem)
        let col = CollectionService.createCollection(title: "长诗集", authorName: "作者", in: context)
        CollectionService.addPoems([poem], to: col, in: context)

        var style = TypesettingStyle.default
        style.fontSize = 18
        style.lineSpacing = 10
        col.typesettingStyle = style

        let input = PaginationBookInput(collection: col, untitledLabel: "无题")
        let paginated = PaginationEngine.paginate(
            input: input,
            pageSize: CGSize(width: 320, height: 480)
        )

        let poemPages = paginated.pages.compactMap { page -> [PoemPageSegment]? in
            if case let .poem(segments, _) = page.kind { return segments }
            return nil
        }.flatMap { $0 }

        XCTAssertGreaterThan(poemPages.count, 1, "Long poem should split across multiple pages")
        let reconstructedBody = poemPages.map(\.bodyChunk).joined()
        XCTAssertEqual(reconstructedBody, stanzas, "Pagination must never drop or alter any character or whitespace")
    }

    func testPaginationReadingOrderAndAccurateTOCPageNumbers() throws {
        let poem1 = Poem(title: "晨光", body: "清晨的微光")
        let poem2 = Poem(title: "夜色", body: "星辰落在屋檐")
        context.insert(poem1)
        context.insert(poem2)

        let col = CollectionService.createCollection(title: "完整诗集", authorName: "林默", in: context)
        CollectionService.addNode(kind: .dedication, title: "题赠", textContent: "赠予远方", to: col, in: context)
        CollectionService.addNode(kind: .preface, title: "序言", textContent: "序言正文", to: col, in: context)
        CollectionService.addNode(kind: .chapter, title: "卷一", to: col, in: context)
        CollectionService.addPoems([poem1], to: col, in: context)
        CollectionService.addNode(kind: .blankPage, to: col, in: context)
        CollectionService.addPoems([poem2], to: col, in: context)
        CollectionService.addNode(kind: .afterword, title: "后记", textContent: "写于冬夜", to: col, in: context)

        let input = PaginationBookInput(collection: col, untitledLabel: "无题")
        let paginated = PaginationEngine.paginate(
            input: input,
            pageSize: CGSize(width: 390, height: 844)
        )

        // Verify reading order: Cover, TitlePage, Dedication, Preface, TOC, Chapter, Poem1, BlankPage, Poem2, Afterword, BackCover
        XCTAssertEqual(paginated.pages.count, 11)
        if case .cover = paginated.pages[0].kind {} else { XCTFail("Expected cover at 0") }
        if case .titlePage = paginated.pages[1].kind {} else { XCTFail("Expected titlePage at 1") }
        if case .frontMatter(kind: .dedication, _, _, _, _) = paginated.pages[2].kind {} else { XCTFail("Expected dedication at 2") }
        if case .frontMatter(kind: .preface, _, _, _, _) = paginated.pages[3].kind {} else { XCTFail("Expected preface at 3") }
        if case .tableOfContents = paginated.pages[4].kind {} else { XCTFail("Expected TOC at 4") }
        if case .chapter = paginated.pages[5].kind {} else { XCTFail("Expected chapter at 5") }
        if case .poem = paginated.pages[6].kind {} else { XCTFail("Expected poem1 at 6") }
        if case .blankPage = paginated.pages[7].kind {} else { XCTFail("Expected blankPage at 7") }
        if case .poem = paginated.pages[8].kind {} else { XCTFail("Expected poem2 at 8") }
        if case .frontMatter(kind: .afterword, _, _, _, _) = paginated.pages[9].kind {} else { XCTFail("Expected afterword at 9") }
        if case .backCover = paginated.pages[10].kind {} else { XCTFail("Expected backCover at 10") }

        // Verify TOC entries point to exact pageIndex
        for entry in paginated.tocEntries {
            XCTAssertTrue(paginated.pages[entry.pageIndex].itemIDs.contains(entry.itemId))
        }
    }

    func testReadingProgressPersistenceAndSharedPoemPaging() throws {
        let p1 = Poem(title: "短诗甲", body: "一\n二")
        let p2 = Poem(title: "短诗乙", body: "三\n四")
        context.insert(p1)
        context.insert(p2)

        let col = CollectionService.createCollection(title: "合页集", in: context)
        var style = TypesettingStyle.default
        style.poemStartsOnNewPage = false
        col.typesettingStyle = style
        CollectionService.addPoems([p1, p2], to: col, in: context)

        let input = PaginationBookInput(collection: col, untitledLabel: "无题")
        let paginated = PaginationEngine.paginate(
            input: input,
            pageSize: CGSize(width: 390, height: 844)
        )
        let poemPages = paginated.pages.filter {
            if case .poem = $0.kind { return true }
            return false
        }
        XCTAssertEqual(poemPages.count, 1, "Two short poems should share one page when poemStartsOnNewPage is false")

        let key = ReadingProgressService.targetKey(for: col.id)
        ReadingProgressService.saveProgress(targetKey: key, currentPageIndex: 3, totalPages: paginated.pages.count, in: context)
        let loaded = ReadingProgressService.loadProgress(for: key, in: context)
        XCTAssertEqual(loaded?.currentPageIndex, 3)
    }

    // MARK: - Phase 4 Tests

    func testEditionImmutabilityAcrossManuscriptAndDraftEdits() throws {
        let poem = Poem(title: "雪夜", body: "第一版雪落无声")
        context.insert(poem)
        let col = CollectionService.createCollection(title: "冬日诗集", authorName: "林默", in: context)
        CollectionService.addNode(kind: .chapter, title: "第一章", to: col, in: context)
        CollectionService.addPoems([poem], to: col, in: context)

        let v1 = EditionService.finalizeEdition(from: col, versionNumber: "v1.0", in: context)
        XCTAssertEqual(v1.versionNumber, "v1.0")
        XCTAssertEqual(EditionService.poemCount(in: v1), 1)

        // Mutate original poem & collection typesetting
        poem.title = "雪夜（新版）"
        poem.body = "第二版大雪纷飞"
        var newStyle = col.typesettingStyle
        newStyle.fontSize = 24
        col.typesettingStyle = newStyle
        try context.save()

        // v1 must remain completely unchanged
        let v1PoemSnap = v1.snapshotItems.first(where: { $0.kind == .poem })
        XCTAssertEqual(v1PoemSnap?.title, "雪夜")
        XCTAssertEqual(v1PoemSnap?.textContent, "第一版雪落无声")
        XCTAssertEqual(v1.typesettingStyle.fontSize, 17)

        // Finalize v2.0 and verify both editions coexist independently
        let v2 = EditionService.finalizeEdition(from: col, versionNumber: "v2.0", in: context)
        let v2PoemSnap = v2.snapshotItems.first(where: { $0.kind == .poem })
        XCTAssertEqual(v2PoemSnap?.title, "雪夜（新版）")
        XCTAssertEqual(v2.typesettingStyle.fontSize, 24)
        XCTAssertEqual(col.editions.count, 2)

        // Create editable draft from v1
        let draftFromV1 = EditionService.createDraft(from: v1, draftSuffix: "（草稿）", in: context)
        XCTAssertTrue(draftFromV1.title.contains("v1.0"))
        XCTAssertEqual(draftFromV1.sortedItems.count, 2)
    }

    func testGiftEditionsAndSelectablePDFExport() async throws {
        let poem = Poem(title: "致远方", body: "  海风吹过灯塔\n\n  All the lights remain.")
        context.insert(poem)
        let col = CollectionService.createCollection(title: "海风集", authorName: "苏叶", in: context)
        CollectionService.addNode(kind: .preface, title: "序", textContent: "写于海岸", to: col, in: context)
        CollectionService.addPoems([poem], to: col, in: context)
        CollectionService.addNode(kind: .blankPage, to: col, in: context)
        CollectionService.addNode(kind: .afterword, title: "后记", textContent: "海风未歇", to: col, in: context)

        let edition = EditionService.finalizeEdition(from: col, versionNumber: "v1.0", in: context)

        // Create two distinct GiftEditions for the same Edition
        let gift1 = EditionService.createGiftEdition(
            for: edition,
            recipientName: "阿青",
            dedicationMessage: "愿你常读到好诗。",
            showGiftCode: true,
            in: context
        )
        let gift2 = EditionService.createGiftEdition(
            for: edition,
            recipientName: "陈先生",
            dedicationMessage: "冬安。",
            showGiftCode: false,
            in: context
        )
        XCTAssertNotEqual(gift1.giftCode, gift2.giftCode)
        XCTAssertEqual(edition.giftEditions.count, 2)
        // Original edition items untouched
        XCTAssertEqual(edition.snapshotItems.count, 4)

        // Export Gift PDF and verify via PDFKit that text is selectable/searchable
        let pdfResult = try await PDFExportService.exportPDF(
            input: PaginationBookInput(edition: edition, giftEdition: gift1, giftTitleLabel: "专属题赠"),
            fileName: "GiftTest-\(gift1.giftCode)",
            pageSizePreset: .a5,
            recordKind: .giftPDF,
            in: context
        )
        XCTAssertGreaterThan(pdfResult.fileSizeBytes, 0)
        let pdfDoc = try XCTUnwrap(PDFDocument(url: pdfResult.fileURL))
        XCTAssertEqual(pdfDoc.pageCount, pdfResult.pageCount)

        let fullPDFText = (0..<pdfDoc.pageCount).compactMap { pdfDoc.page(at: $0)?.string }.joined(separator: "\n")
        XCTAssertTrue(fullPDFText.contains("阿青"))
        XCTAssertTrue(fullPDFText.contains(gift1.giftCode))
        XCTAssertTrue(fullPDFText.contains("海风吹过灯塔"))
        XCTAssertTrue(fullPDFText.contains("All the lights remain."))

        // Verify ExportRecord was persisted
        let records = try context.fetch(FetchDescriptor<ExportRecord>())
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.kind, .giftPDF)

        // Verify WebCollectionSnapshot JSON serialization
        let webSnapshot = WebCollectionSnapshot(edition: edition)
        let encoded = try JSONEncoder().encode(webSnapshot)
        let decoded = try JSONDecoder().decode(WebCollectionSnapshot.self, from: encoded)
        XCTAssertEqual(decoded, webSnapshot)
    }

    // MARK: - Phase 5 Edge-Case, Performance, Backup & End-to-End Tests

    func testEdgeCasesEmptyUltraLongEmojiAndSpecialCharacters() throws {
        let emptyPoem = Poem(title: "", body: "")
        let longTitle = String(repeating: "长标题", count: 1000) // 3,000 chars
        let specialBody = "🌙 星辰 & Symbols: <>&\"'\n\tTab + Emoji 🍂📜\n\nMixed English & 中文排版测试 1234567890"
        let specialPoem = Poem(title: longTitle, body: specialBody)

        context.insert(emptyPoem)
        context.insert(specialPoem)

        let col = CollectionService.createCollection(title: "边界测试集", in: context)
        CollectionService.addPoems([emptyPoem, specialPoem], to: col, in: context)

        let paginated = PaginationEngine.paginate(
            input: PaginationBookInput(collection: col, untitledLabel: "无题"),
            pageSize: CGSize(width: 375, height: 667)
        )
        XCTAssertGreaterThanOrEqual(paginated.pages.count, 4)

        let allBodyChunks = paginated.pages.compactMap { page -> [PoemPageSegment]? in
            if case let .poem(segs, _) = page.kind { return segs }
            return nil
        }.flatMap { $0 }.map(\.bodyChunk).joined()

        XCTAssertTrue(allBodyChunks.contains(specialBody))
    }

    func testScaleAndPerformance300Poems() throws {
        var poems: [Poem] = []
        for i in 0..<300 {
            let p = Poem(
                title: "手稿第 \(i) 首",
                body: "第一行 \(i)\n第二行风吹过树梢\n\n第三行留白"
            )
            context.insert(p)
            poems.append(p)
        }
        try context.save()

        let startFilter = Date()
        let matches = PoemService.filterPoems(poems, filter: .all, query: "299")
        let filterElapsed = Date().timeIntervalSince(startFilter)
        XCTAssertEqual(matches.count, 1)
        XCTAssertLessThan(filterElapsed, 1.0)

        let col = CollectionService.createCollection(title: "百首诗集", in: context)
        CollectionService.addPoems(Array(poems.prefix(100)), to: col, in: context)

        let startPaginate = Date()
        let paginated = PaginationEngine.paginate(
            input: PaginationBookInput(collection: col, untitledLabel: "无题"),
            pageSize: CGSize(width: 390, height: 844)
        )
        let paginateElapsed = Date().timeIntervalSince(startPaginate)
        XCTAssertGreaterThan(paginated.pages.count, 100)
        XCTAssertLessThan(paginateElapsed, 5.0)
    }

    func testEndToEndBackupValidateMergeOverwriteAndCorruptionSafety() async throws {
        let profile = FolioModelContainer.ensureAuthorProfile(in: context)
        profile.penName = "顾城"

        let p1 = Poem(title: "一代人", body: "黑夜给了我黑色的眼睛\n我却用它寻找光明")
        context.insert(p1)
        PoemService.recordRevisionIfNeeded(for: p1, note: "v1", force: true, in: context)

        let col = CollectionService.createCollection(title: "黑夜诗选", authorName: "顾城", in: context)
        col.coverStyle = CoverStyle.preset(for: .classicCloth)
        CollectionService.addNode(kind: .chapter, title: "第一辑", to: col, in: context)
        CollectionService.addPoems([p1], to: col, in: context)

        let edition = EditionService.finalizeEdition(from: col, versionNumber: "v1.0", in: context)
        let gift = EditionService.createGiftEdition(for: edition, recipientName: "友人", dedicationMessage: "赠君", in: context)
        _ = try await PDFExportService.exportPDF(
            input: PaginationBookInput(edition: edition, giftEdition: gift),
            fileName: "E2E-BackupTest",
            in: context
        )

        // Export backup JSON
        let backupData = try BackupService.exportBackupData(in: context)

        // Corrupted / tampered backup must fail validation without touching existing data
        var tampered = backupData
        tampered[tampered.count / 2] ^= 0xFF
        XCTAssertThrowsError(try BackupService.restoreBackup(from: tampered, mode: .overwrite, in: context))
        XCTAssertEqual((try context.fetch(FetchDescriptor<Poem>())).count, 1)

        // Restore into a completely fresh in-memory container (Overwrite)
        let freshContainer = try FolioModelContainer.makeContainer(inMemory: true)
        let freshContext = freshContainer.mainContext
        let summary = try BackupService.restoreBackup(from: backupData, mode: .overwrite, in: freshContext)
        XCTAssertEqual(summary.poemsRestored, 1)
        XCTAssertEqual(summary.collectionsRestored, 1)
        XCTAssertEqual(summary.editionsRestored, 1)

        let restoredPoems = try freshContext.fetch(FetchDescriptor<Poem>())
        XCTAssertEqual(restoredPoems.first?.title, "一代人")
        XCTAssertEqual(restoredPoems.first?.revisions.count, 1)

        let restoredEditions = try freshContext.fetch(FetchDescriptor<Edition>())
        XCTAssertEqual(restoredEditions.first?.giftEditions.count, 1)

        // Merge restore: adding a new poem locally then merging backup keeps the new poem
        let extra = Poem(title: "新诗", body: "不被覆盖")
        freshContext.insert(extra)
        try freshContext.save()

        let mergeSummary = try BackupService.restoreBackup(from: backupData, mode: .merge, in: freshContext)
        XCTAssertEqual(mergeSummary.poemsRestored, 0)
        XCTAssertEqual((try freshContext.fetch(FetchDescriptor<Poem>())).count, 2)
    }

    func testPoemSortingAndBatchDelete() throws {
        let now = Date()
        let pA = Poem(title: "B 诗", body: "b", createdAt: now.addingTimeInterval(-100), updatedAt: now.addingTimeInterval(-10))
        let pB = Poem(title: "A 诗", body: "a", createdAt: now.addingTimeInterval(-200), updatedAt: now)
        context.insert(pA)
        context.insert(pB)

        XCTAssertEqual(PoemService.sortPoems([pA, pB], by: .updatedAt).map(\.id), [pB.id, pA.id])
        XCTAssertEqual(PoemService.sortPoems([pA, pB], by: .createdAt).map(\.id), [pA.id, pB.id])
        XCTAssertEqual(PoemService.sortPoems([pA, pB], by: .title).map(\.id), [pB.id, pA.id])

        PoemService.deletePoems([pA, pB], in: context)
        XCTAssertTrue(((try? context.fetch(FetchDescriptor<Poem>())) ?? []).isEmpty)
    }

    func testPoemSortingDirectionsAndStableTieBreakers() throws {
        let now = Date()
        let idLow = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let idHigh = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

        let p1 = Poem(id: idHigh, title: "A 诗", body: "1", createdAt: now, updatedAt: now)
        let p2 = Poem(id: idLow, title: "A 诗", body: "2", createdAt: now, updatedAt: now)
        let p3 = Poem(title: "B 诗", body: "3", createdAt: now.addingTimeInterval(-50), updatedAt: now.addingTimeInterval(-50))

        // Defaults: dates descending, title ascending
        XCTAssertEqual(PoemSortOrder.updatedAt.defaultDirection, .descending)
        XCTAssertEqual(PoemSortOrder.createdAt.defaultDirection, .descending)
        XCTAssertEqual(PoemSortOrder.title.defaultDirection, .ascending)

        // Ascending & descending on updatedAt and createdAt
        XCTAssertEqual(
            PoemService.sortPoems([p1, p3], by: .updatedAt, direction: .ascending).map(\.id),
            [p3.id, p1.id]
        )
        XCTAssertEqual(
            PoemService.sortPoems([p1, p3], by: .createdAt, direction: .ascending).map(\.id),
            [p3.id, p1.id]
        )

        // Descending on title ("B 诗" > "A 诗")
        XCTAssertEqual(
            PoemService.sortPoems([p1, p3], by: .title, direction: .descending).map(\.id),
            [p3.id, p1.id]
        )

        // Stable tie-breaker when dates & titles are identical (idLow < idHigh regardless of input order)
        let tieA = PoemService.sortPoems([p1, p2], by: .updatedAt, direction: .descending).map(\.id)
        let tieB = PoemService.sortPoems([p2, p1], by: .updatedAt, direction: .descending).map(\.id)
        XCTAssertEqual(tieA, [idLow, idHigh])
        XCTAssertEqual(tieA, tieB)
    }

    func testFolioDateFormatterAdaptiveNaturalDayRules() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let zhLocale = Locale(identifier: "zh-Hans")
        let enLocale = Locale(identifier: "en_US")

        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 0, minute: 5))!
        // Today (same calendar day)
        let todayDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 0, minute: 1))!
        let todayStr = FolioDateFormatter.adaptiveString(for: todayDate, relativeTo: now, calendar: cal, locale: zhLocale, yesterdayLabel: "昨天")
        XCTAssertFalse(todayStr.contains("12月"))
        XCTAssertTrue(todayStr.contains(":"))

        // Yesterday (23:55 on Dec 30 is only 10 minutes before now, but MUST be "昨天" by calendar day)
        let yesterdayDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 23, minute: 55))!
        XCTAssertEqual(
            FolioDateFormatter.adaptiveString(for: yesterdayDate, relativeTo: now, calendar: cal, locale: zhLocale, yesterdayLabel: "昨天"),
            "昨天"
        )
        XCTAssertEqual(
            FolioDateFormatter.adaptiveString(for: yesterdayDate, relativeTo: now, calendar: cal, locale: enLocale, yesterdayLabel: "Yesterday"),
            "Yesterday"
        )

        // Same year (Dec 28, 2026) -> month + day, no year
        let sameYearDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 14, minute: 35))!
        let sameYearZh = FolioDateFormatter.adaptiveString(for: sameYearDate, relativeTo: now, calendar: cal, locale: zhLocale, yesterdayLabel: "昨天")
        XCTAssertTrue(sameYearZh.contains("12") && sameYearZh.contains("28") && !sameYearZh.contains("2026"))

        // Different year (Dec 28, 2025) -> full year + month + day
        let prevYearDate = cal.date(from: DateComponents(year: 2025, month: 12, day: 28, hour: 14, minute: 35))!
        let prevYearZh = FolioDateFormatter.adaptiveString(for: prevYearDate, relativeTo: now, calendar: cal, locale: zhLocale, yesterdayLabel: "昨天")
        XCTAssertTrue(prevYearZh.contains("2025") && prevYearZh.contains("12") && prevYearZh.contains("28"))
    }

    func testRevisionLineDiffAndSchemaVersion() throws {
        XCTAssertEqual(FolioSchemaV1.versionIdentifier, Schema.Version(1, 0, 0))

        let oldBody = "第一行\n旧的第二行\n第三行"
        let newBody = "第一行\n新的第二行\n第三行\n新增第四行"
        let diff = PoemService.computeLineDiff(from: oldBody, to: newBody)

        XCTAssertTrue(diff.contains { $0.kind == .removed && $0.text == "旧的第二行" })
        XCTAssertTrue(diff.contains { $0.kind == .added && $0.text == "新的第二行" })
        XCTAssertTrue(diff.contains { $0.kind == .added && $0.text == "新增第四行" })
        XCTAssertTrue(diff.contains { $0.kind == .unchanged && $0.text == "第一行" })
    }

    func testCollectionSortTitlePageEpigraphOverrideAndBatchOps() throws {
        let now = Date()
        let c1 = CollectionService.createCollection(title: "甲集", in: context)
        c1.createdAt = now.addingTimeInterval(-100)
        c1.updatedAt = now.addingTimeInterval(-10)
        c1.sortOrder = 1

        let c2 = CollectionService.createCollection(title: "乙集", in: context)
        c2.createdAt = now.addingTimeInterval(-200)
        c2.updatedAt = now
        c2.sortOrder = 0

        XCTAssertEqual(CollectionService.sortCollections([c1, c2], by: .updatedAt).map(\.id), [c2.id, c1.id])
        XCTAssertEqual(CollectionService.sortCollections([c1, c2], by: .createdAt).map(\.id), [c1.id, c2.id])
        XCTAssertEqual(CollectionService.sortCollections([c1, c2], by: .custom).map(\.id), [c2.id, c1.id])

        // TitlePage + EpigraphOverride + Batch move/remove
        let p1 = Poem(title: "诗一", body: "正文一", epigraph: "原题记")
        let p2 = Poem(title: "诗二", body: "正文二")
        context.insert(p1)
        context.insert(p2)

        CollectionService.addNode(kind: .titlePage, title: "扉页", to: c1, in: context)
        let ch = CollectionService.addNode(kind: .chapter, title: "卷一", to: c1, in: context)
        CollectionService.addPoems([p1, p2], to: c1, in: context)

        let p1Node = try XCTUnwrap(c1.sortedItems.first(where: { $0.poem?.id == p1.id }))
        let p2Node = try XCTUnwrap(c1.sortedItems.first(where: { $0.poem?.id == p2.id }))
        p1Node.epigraphOverride = "诗集专用题记"

        // Verify original Poem.epigraph is untouched while PaginationBookInput uses override
        XCTAssertEqual(p1.epigraph, "原题记")
        let pageInput = PaginationBookInput(collection: c1, untitledLabel: "无题")
        XCTAssertEqual(pageInput.items.first(where: { $0.id == p1Node.id })?.epigraph, "诗集专用题记")

        // Batch move & batch remove without deleting Poems
        CollectionService.moveNodes([p1Node, p2Node], toChapter: ch, in: c1, in: context)
        CollectionService.removeNodes([p1Node, p2Node], from: c1, in: context)
        XCTAssertEqual(c1.sortedItems.map(\.kind), [.titlePage, .chapter])
        XCTAssertEqual(((try? context.fetch(FetchDescriptor<Poem>())) ?? []).count, 2)
    }

    func testBookTrimSizePageNumbersLayoutCacheAndDesignPresets() async throws {
        XCTAssertEqual(PageNumberStyle.arabic.format(4), "4")
        XCTAssertEqual(PageNumberStyle.padded.format(4), "04")
        XCTAssertEqual(PageNumberStyle.roman.format(4), "IV")

        XCTAssertEqual(BookTrimSize.a5.pointSize, CGSize(width: 420, height: 595))
        XCTAssertEqual(BookTrimSize.b6.pointSize, CGSize(width: 354, height: 499))
        XCTAssertEqual(BookTrimSize.square.pointSize, CGSize(width: 480, height: 480))

        // Save and apply DesignPreset
        let defaults = UserDefaults(suiteName: "FolioPresetTest")!
        defaults.removePersistentDomain(forName: "FolioPresetTest")
        var style = TypesettingStyle.default
        style.bookTrimSize = .b6
        style.pageNumberStyle = .roman
        style.paragraphSpacing = 18
        let cover = CoverStyle.preset(for: .traditionalLiterary)

        let preset = DesignPresetService.savePreset(
            name: "传统竖排 B6",
            coverStyle: cover,
            typesettingStyle: style,
            userDefaults: defaults
        )
        let col = CollectionService.createCollection(title: "测试诗集", in: context)
        DesignPresetService.applyPreset(preset, to: col, in: context)
        XCTAssertEqual(col.typesettingStyle.bookTrimSize, .b6)
        XCTAssertEqual(col.typesettingStyle.pageNumberStyle, .roman)
        XCTAssertEqual(col.coverStyle.template, .traditionalLiterary)

        // BookLayoutEngine async + cache consistency
        let poem = Poem(title: "Test", body: "中文与 English mixed line\n\nSecond stanza")
        context.insert(poem)
        CollectionService.addPoems([poem], to: col, in: context)

        let engine = BookLayoutEngine()
        let input = PaginationBookInput(collection: col, untitledLabel: "无题")
        let first = await engine.layoutAsync(input: input)
        let second = engine.layout(input: input)
        XCTAssertEqual(first.pages.count, second.pages.count)
        XCTAssertEqual(first.tocEntries, second.tocEntries)
        XCTAssertEqual(first.trimSize, .b6)
    }

    func testEPUBExportAndPDFOutlineBookmarks() async throws {
        let poem = Poem(title: "夜行船", body: "  灯影在水面摇晃\n\n  Midnight waves.")
        context.insert(poem)
        let col = CollectionService.createCollection(title: "江南集", authorName: "林默", in: context)
        CollectionService.addNode(kind: .preface, title: "序", textContent: "写于秋夜", to: col, in: context)
        CollectionService.addNode(kind: .chapter, title: "卷一", to: col, in: context)
        CollectionService.addPoems([poem], to: col, in: context)

        let edition = EditionService.finalizeEdition(from: col, versionNumber: "v1.0", in: context)
        let gift = EditionService.createGiftEdition(for: edition, recipientName: "友人", dedicationMessage: "秋安", in: context)

        let input = PaginationBookInput(edition: edition, giftEdition: gift, giftTitleLabel: "专属题赠")
        let pdfResult = try await PDFExportService.exportPDF(
            input: input,
            fileName: "Sample-Folio",
            in: context
        )
        let pdfDoc = try XCTUnwrap(PDFDocument(url: pdfResult.fileURL))
        let tocAnnotationsCount = (0..<pdfDoc.pageCount)
            .compactMap { pdfDoc.page(at: $0)?.annotations.count }
            .reduce(0, +)
        XCTAssertGreaterThan(tocAnnotationsCount, 0, "PDF TOC rows should have clickable link destinations")

        let epubResult = try await EPUBExportService.exportEPUB(
            input: input,
            fileName: "Sample-Folio",
            in: context
        )
        XCTAssertGreaterThan(epubResult.fileSizeBytes, 500)
        let epubData = try Data(contentsOf: epubResult.fileURL)
        // Verify ZIP magic header (PK\x03\x04) and mimetype entry at start
        XCTAssertEqual(epubData.prefix(4), Data([0x50, 0x4B, 0x03, 0x04]))
        let epubString = String(decoding: epubData, as: UTF8.self)
        XCTAssertTrue(epubString.contains("application/epub+zip"))
        XCTAssertTrue(epubString.contains("OEBPS/content.opf"))
        XCTAssertTrue(epubString.contains("OEBPS/nav.xhtml"))
        XCTAssertTrue(epubString.contains("  灯影在水面摇晃"))
    }

    func testFullV1EndToEndWorkflow() async throws {
        // 1. Author + Poems with whitespace/indentation
        let profile = FolioModelContainer.ensureAuthorProfile(in: context)
        profile.penName = "林默"
        let p1 = Poem(title: "冬夜", body: "  雪落在窗台\n\n    四格缩进")
        let p2 = Poem(title: "", body: "Untitled spring line")
        context.insert(p1)
        context.insert(p2)
        PoemService.recordRevisionIfNeeded(for: p1, note: "初稿", force: true, in: context)

        // 2. Collection + Arrange + Cover + Typesetting (A5)
        let col = CollectionService.createCollection(title: "冬与春", authorName: "林默", in: context)
        col.coverStyle = CoverStyle.preset(for: .traditionalLiterary)
        col.coverStyle.backCoverNote = "私人诗选"
        var ts = TypesettingStyle.default
        ts.bookTrimSize = .a5
        ts.pageNumberStyle = .padded
        col.typesettingStyle = ts

        CollectionService.addNode(kind: .preface, title: "序", textContent: "写于岁末", to: col, in: context)
        CollectionService.addNode(kind: .chapter, title: "卷一", to: col, in: context)
        CollectionService.addPoems([p1, p2], to: col, in: context)

        // 3. Layout & Reading Progress
        let paginated = await BookLayoutEngine.shared.layoutAsync(
            input: PaginationBookInput(collection: col, untitledLabel: "无题")
        )
        XCTAssertGreaterThanOrEqual(paginated.pages.count, 7)
        let progressKey = ReadingProgressService.targetKey(for: col.id)
        ReadingProgressService.saveProgress(targetKey: progressKey, currentPageIndex: 4, totalPages: paginated.pages.count, in: context)

        // 4. Finalize Edition + Gift Edition
        let v1 = EditionService.finalizeEdition(from: col, versionNumber: "v1.0", in: context)
        let gift = EditionService.createGiftEdition(for: v1, recipientName: "故人", dedicationMessage: "展卷如晤", in: context)

        // 5. Export PDF & EPUB
        let giftInput = PaginationBookInput(edition: v1, giftEdition: gift, giftTitleLabel: "专属题赠")
        let pdf = try await PDFExportService.exportPDF(input: giftInput, fileName: "E2E-V1", recordKind: .giftPDF, in: context)
        let epub = try await EPUBExportService.exportEPUB(input: giftInput, fileName: "E2E-V1", in: context)
        XCTAssertGreaterThan(pdf.fileSizeBytes, 0)
        XCTAssertGreaterThan(epub.fileSizeBytes, 0)

        // 6. Backup & Full Overwrite Restore into fresh container
        let backup = try BackupService.exportBackupData(in: context)
        let freshContainer = try FolioModelContainer.makeContainer(inMemory: true)
        let freshCtx = freshContainer.mainContext
        let summary = try BackupService.restoreBackup(from: backup, mode: .overwrite, in: freshCtx)
        XCTAssertEqual(summary.poemsRestored, 2)
        XCTAssertEqual(summary.collectionsRestored, 1)
        XCTAssertEqual(summary.editionsRestored, 1)

        let restoredProgress = ReadingProgressService.loadProgress(for: progressKey, in: freshCtx)
        XCTAssertEqual(restoredProgress?.currentPageIndex, 4)
    }
}
