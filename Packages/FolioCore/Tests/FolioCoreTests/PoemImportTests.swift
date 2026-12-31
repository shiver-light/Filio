import SwiftData
import XCTest
@testable import FolioCore

final class PoemImportTests: XCTestCase {

    func testParserHandlesMixedScriptBracketsAndIgnoresInlineBookReferences() {
        let source = """
        这是标题前的无标题文本

        《雪夜》

          窗外的雪\r\n\r\n    她昨晚在读《红楼梦》，久久未眠
          直到天明

        〈冬日書簡〉
        ︽繁體詩題︾
        """

        let result = PoemImportParser.parse(source, options: PoemImportOptions(mode: .auto))
        XCTAssertTrue(result.hasAmbiguity)
        XCTAssertEqual(result.candidates.count, 4)

        // 0: Leading unassigned text preserved as untitled poem
        XCTAssertEqual(result.candidates[0].title, "")
        XCTAssertTrue(result.candidates[0].isUnassignedLeadingText)
        XCTAssertEqual(result.candidates[0].body, "这是标题前的无标题文本")

        // 1: 《雪夜》 preserves blank line, indentation, and inline 《红楼梦》 without splitting
        XCTAssertEqual(result.candidates[1].title, "雪夜")
        XCTAssertTrue(result.candidates[1].body.contains("《红楼梦》"))
        XCTAssertTrue(result.candidates[1].body.contains("  窗外的雪\n\n    她昨晚在读《红楼梦》，久久未眠"))

        // 2 & 3: Consecutive titles (empty body) preserved in order
        XCTAssertEqual(result.candidates[2].title, "冬日書簡")
        XCTAssertEqual(result.candidates[2].body, "")
        XCTAssertEqual(result.candidates[3].title, "繁體詩題")
        XCTAssertEqual(result.candidates[3].body, "")
    }

    func testMarkdownCustomDelimiterAndEncodingDecoding() throws {
        // UTF-8 BOM + CRLF
        let mdText = "# First Poem\r\nLine 1\r\n\r\nLine 3\r\n## Second Poem\r\n  Indented"
        var utf8BOM = Data([0xEF, 0xBB, 0xBF])
        utf8BOM.append(Data(mdText.utf8))
        let decodedUTF8 = try PoemImportParser.decodeText(from: utf8BOM)
        let mdResult = PoemImportParser.parse(decodedUTF8, options: PoemImportOptions(mode: .markdownHeadings))
        XCTAssertEqual(mdResult.candidates.count, 2)
        XCTAssertEqual(mdResult.candidates[0].title, "First Poem")
        XCTAssertEqual(mdResult.candidates[0].body, "Line 1\n\nLine 3")
        XCTAssertEqual(mdResult.candidates[1].title, "Second Poem")
        XCTAssertEqual(mdResult.candidates[1].body, "  Indented")

        // UTF-16 LE BOM
        let customText = "诗一\n正文一\n***\n诗二\n正文二"
        var utf16LE = Data([0xFF, 0xFE])
        utf16LE.append(customText.data(using: .utf16LittleEndian)!)
        let decodedUTF16 = try PoemImportParser.decodeText(from: utf16LE)
        let customResult = PoemImportParser.parse(
            decodedUTF16,
            options: PoemImportOptions(mode: .customDelimiter, customSeparator: "***", treatFirstLineAsTitleWithSeparator: true)
        )
        XCTAssertEqual(customResult.candidates.count, 2)
        XCTAssertEqual(customResult.candidates[0].title, "诗一")
        XCTAssertEqual(customResult.candidates[1].title, "诗二")

        // DOCX reserved error
        XCTAssertEqual(PoemImportFileFormat.detect(from: URL(fileURLWithPath: "/tmp/a.docx")), .docx)
    }

    @MainActor
    func test500PoemBatchImportDuplicateDetectionCollectionAndUndo() throws {
        let container = try FolioModelContainer.makeContainer(inMemory: true)
        let context = container.mainContext
        let batchStore = InMemoryImportBatchStore()

        // Existing poem for duplicate detection
        let existing = Poem(title: "第 1 首", body: "  第 1 首正文\n\n    落雪无声")
        context.insert(existing)
        let collection = Collection(title: "五百首诗集")
        context.insert(collection)
        try context.save()

        // Generate 500 original poems
        var lines: [String] = []
        for i in 1...500 {
            lines.append("《第 \(i) 首》")
            lines.append("  第 \(i) 首正文\n\n    落雪无声")
        }
        let bulkText = lines.joined(separator: "\n")

        let parsed = PoemImportParser.parse(bulkText, options: PoemImportOptions(mode: .bookTitleMarks))
        XCTAssertEqual(parsed.candidates.count, 500)

        let marked = PoemImportService.markDuplicates(in: parsed.candidates, existingPoems: [existing])
        XCTAssertTrue(marked[0].isDuplicate)
        XCTAssertFalse(marked[0].isSelected)
        XCTAssertEqual(marked.filter(\.isSelected).count, 499)

        let batch = try PoemImportService.commitImport(
            candidates: marked,
            sourceLabel: "500-poems.txt",
            targetCollection: collection,
            in: context,
            batchStore: batchStore
        )

        XCTAssertEqual(batch.importedCount, 499)
        XCTAssertEqual(batch.skippedDuplicateCount, 1)

        let allPoemsAfterImport = try context.fetch(FetchDescriptor<Poem>())
        XCTAssertEqual(allPoemsAfterImport.count, 500) // 1 existing + 499 imported
        XCTAssertEqual(collection.sortedItems.count, 499)

        // Undo entire batch -> leaves only the original existing poem
        let removed = try PoemImportService.undoBatch(batch, in: context, batchStore: batchStore)
        XCTAssertEqual(removed, 499)

        let allPoemsAfterUndo = try context.fetch(FetchDescriptor<Poem>())
        XCTAssertEqual(allPoemsAfterUndo.count, 1)
        XCTAssertEqual(allPoemsAfterUndo.first?.id, existing.id)
        XCTAssertEqual(collection.sortedItems.count, 0)
    }

    func testAllNineBracketStylesNestedPunctuationTogglesAndDemotion() {
        let mixedBatch = """
        《关于「冬夜」的诗》
        正文一
        〈小引〉
        正文二
        『台湾文学体』
        正文三
        「这是一句独立引语」
        正文四
        ︽竖排双书名︾
        正文五
        ︿竖排单书名﹀
        正文六
        ﹃竖排双引号﹄
        正文七
        ﹁竖排单引号﹂
        正文八
        【方头括号标题】
        《甲》与《乙》并列于正文行
        """

        let allEnabled = PoemImportParser.parse(mixedBatch, options: PoemImportOptions(mode: .auto))
        XCTAssertTrue(allEnabled.hasAmbiguity)
        XCTAssertEqual(allEnabled.candidates.count, 9)
        XCTAssertEqual(allEnabled.candidates[0].title, "关于「冬夜」的诗")
        XCTAssertEqual(allEnabled.candidates[1].title, "小引")
        XCTAssertEqual(allEnabled.candidates[2].title, "台湾文学体")
        XCTAssertEqual(allEnabled.candidates[3].title, "这是一句独立引语")
        XCTAssertEqual(allEnabled.candidates[4].title, "竖排双书名")
        XCTAssertEqual(allEnabled.candidates[5].title, "竖排单书名")
        XCTAssertEqual(allEnabled.candidates[6].title, "竖排双引号")
        XCTAssertEqual(allEnabled.candidates[7].title, "竖排单引号")
        XCTAssertEqual(allEnabled.candidates[8].title, "方头括号标题")
        // Two bracketed items on one line are NOT split into titles
        XCTAssertEqual(allEnabled.candidates[8].body, "《甲》与《乙》并列于正文行")

        // Demote standalone corner quote 「这是一句独立引语」 back into 『台湾文学体』's body
        var mutable = allEnabled.candidates
        PoemImportParser.demoteTitleToPreviousBody(at: 3, in: &mutable)
        XCTAssertEqual(mutable.count, 8)
        XCTAssertTrue(mutable[2].body.contains("「这是一句独立引语」"))
        XCTAssertTrue(mutable[2].body.contains("正文四"))

        // Disable singleCorner (「」) and lenticular (【】) individually
        var restricted = Set(TitleBracketStyle.allCases)
        restricted.remove(.singleCorner)
        restricted.remove(.lenticular)
        let filtered = PoemImportParser.parse(
            mixedBatch,
            options: PoemImportOptions(mode: .bookTitleMarks, enabledBracketStyles: restricted)
        )
        XCTAssertEqual(filtered.candidates.count, 7)
        XCTAssertTrue(filtered.candidates[2].body.contains("「这是一句独立引语」"))
        XCTAssertTrue(filtered.candidates[6].body.contains("【方头括号标题】"))
    }
}
