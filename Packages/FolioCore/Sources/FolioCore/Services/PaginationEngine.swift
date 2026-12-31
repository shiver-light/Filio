import Foundation
import CoreText
import CoreGraphics
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Pagination Data Structures

public struct PaginatedTOCEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let itemId: UUID
    public let kind: CollectionItemKind
    public let title: String
    public let chapterNumber: Int?
    public let indentLevel: Int
    public let pageIndex: Int
    public let displayPageNumber: Int

    public init(
        itemId: UUID,
        kind: CollectionItemKind,
        title: String,
        chapterNumber: Int? = nil,
        indentLevel: Int = 0,
        pageIndex: Int,
        displayPageNumber: Int
    ) {
        self.id = itemId
        self.itemId = itemId
        self.kind = kind
        self.title = title
        self.chapterNumber = chapterNumber
        self.indentLevel = indentLevel
        self.pageIndex = pageIndex
        self.displayPageNumber = displayPageNumber
    }
}

public struct PoemPageSegment: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let poemItemId: UUID
    public let title: String?
    public let epigraph: String?
    public let bodyChunk: String
    public let footer: String?
    public let isContinuation: Bool
    public let style: TypesettingStyle

    public init(
        id: UUID = UUID(),
        poemItemId: UUID,
        title: String?,
        epigraph: String?,
        bodyChunk: String,
        footer: String?,
        isContinuation: Bool,
        style: TypesettingStyle
    ) {
        self.id = id
        self.poemItemId = poemItemId
        self.title = title
        self.epigraph = epigraph
        self.bodyChunk = bodyChunk
        self.footer = footer
        self.isContinuation = isContinuation
        self.style = style
    }
}

public enum BookPageKind: Equatable, Sendable {
    case cover
    case titlePage(title: String, subtitle: String, author: String, summary: String)
    case frontMatter(kind: CollectionItemKind, title: String?, textChunk: String, isContinuation: Bool, style: TypesettingStyle)
    case tableOfContents(entries: [PaginatedTOCEntry], style: TypesettingStyle)
    case chapter(number: Int, title: String, style: TypesettingStyle)
    case poem(segments: [PoemPageSegment], style: TypesettingStyle)
    case imageInsert(title: String, imageData: Data?, style: TypesettingStyle)
    case blankPage(style: TypesettingStyle)
    case backCover(title: String, author: String, note: String)
}

public struct BookPage: Identifiable, Equatable, Sendable {
    public let id: Int
    public let pageNumber: Int?
    public let kind: BookPageKind
    public let itemIDs: [UUID]

    public init(id: Int, pageNumber: Int?, kind: BookPageKind, itemIDs: [UUID] = []) {
        self.id = id
        self.pageNumber = pageNumber
        self.kind = kind
        self.itemIDs = itemIDs
    }
}

public struct PaginatedBook: Equatable, Sendable {
    public let trimSize: BookTrimSize
    public let pages: [BookPage]
    public let tocEntries: [PaginatedTOCEntry]

    public init(trimSize: BookTrimSize = .a5, pages: [BookPage], tocEntries: [PaginatedTOCEntry]) {
        self.trimSize = trimSize
        self.pages = pages
        self.tocEntries = tocEntries
    }

    public func pageIndex(for itemId: UUID) -> Int? {
        pages.firstIndex { $0.itemIDs.contains(itemId) }
    }
}

/// Platform-agnostic book input so PaginationEngine works for both Collection drafts and Edition snapshots.
public struct PaginationBookInput: Sendable {
    public let title: String
    public let subtitle: String
    public let authorName: String
    public let summary: String
    public let coverStyle: CoverStyle
    public let typesettingStyle: TypesettingStyle
    public let items: [EditionItemSnapshot]

    public init(
        title: String,
        subtitle: String,
        authorName: String,
        summary: String,
        coverStyle: CoverStyle,
        typesettingStyle: TypesettingStyle,
        items: [EditionItemSnapshot]
    ) {
        self.title = title
        self.subtitle = subtitle
        self.authorName = authorName
        self.summary = summary
        self.coverStyle = coverStyle
        self.typesettingStyle = typesettingStyle
        self.items = items
    }

    @MainActor
    public init(collection: Collection, untitledLabel: String) {
        self.title = collection.title
        self.subtitle = collection.subtitle
        self.authorName = collection.authorName
        self.summary = collection.summary
        self.coverStyle = collection.coverStyle
        self.typesettingStyle = collection.typesettingStyle
        self.items = collection.sortedItems.map { item in
            if item.kind == .poem, let poem = item.poem {
                return EditionItemSnapshot(
                    id: item.id,
                    orderIndex: item.orderIndex,
                    kind: .poem,
                    title: poem.title,
                    textContent: poem.body,
                    epigraph: item.epigraphOverride.isEmpty ? poem.epigraph : item.epigraphOverride,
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
                    orderIndex: item.orderIndex,
                    kind: item.kind,
                    title: item.title,
                    textContent: item.textContent,
                    imageData: item.imageData,
                    typesettingOverride: item.typesettingOverride
                )
            }
        }
    }

    /// Initializes pagination input from an immutable `Edition` snapshot and optional `GiftEdition` dedication.
    @MainActor
    public init(edition: Edition, giftEdition: GiftEdition? = nil, giftTitleLabel: String = "专属赠阅") {
        self.title = edition.collectionTitle
        self.subtitle = edition.collectionSubtitle
        self.authorName = edition.authorName
        self.summary = edition.summary
        self.coverStyle = edition.coverStyle
        self.typesettingStyle = edition.typesettingStyle

        var resolvedItems = edition.snapshotItems
        if let gift = giftEdition {
            var lines: [String] = []
            if !gift.recipientName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append("赠：\(gift.recipientName)")
                lines.append("")
            }
            if !gift.dedicationMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append(gift.dedicationMessage)
                lines.append("")
            }
            lines.append(gift.giftDate.formatted(date: .long, time: .omitted))
            if gift.showGiftCode && !gift.giftCode.isEmpty {
                lines.append("No. \(gift.giftCode)")
            }
            let giftNode = EditionItemSnapshot(
                orderIndex: -1,
                kind: .dedication,
                title: giftTitleLabel,
                textContent: lines.joined(separator: "\n")
            )
            resolvedItems.insert(giftNode, at: 0)
        }
        self.items = resolvedItems
    }
}

public struct PaginationLabels: Sendable {
    public let untitled: String
    public let preface: String
    public let dedication: String
    public let afterword: String
    public let tableOfContents: String
    public let chapterFormat: String

    public init(
        untitled: String = "无题",
        preface: String = "序言",
        dedication: String = "题赠",
        afterword: String = "后记",
        tableOfContents: String = "目录",
        chapterFormat: String = "第 %d 章 · %@"
    ) {
        self.untitled = untitled
        self.preface = preface
        self.dedication = dedication
        self.afterword = afterword
        self.tableOfContents = tableOfContents
        self.chapterFormat = chapterFormat
    }
}

// MARK: - CoreText Pagination Engine

public enum PaginationEngine {
    /// Paginates an entire book into ordered `BookPage`s with exact CoreText text splitting and TOC page numbers.
    public static func paginate(
        input: PaginationBookInput,
        pageSize: CGSize,
        readerPreferences: ReaderPreferences = .default,
        labels: PaginationLabels = PaginationLabels()
    ) -> PaginatedBook {
        let safeSize = CGSize(
            width: max(220, pageSize.width),
            height: max(320, pageSize.height)
        )
        let baseStyle = scaledStyle(input.typesettingStyle, by: readerPreferences.fontScale)

        // Partition items into reading sections:
        // Front matter (dedication, preface before body), Body (chapters, poems, imageInserts, blankPages), Back matter (afterword)
        let dedications = input.items.filter { $0.kind == .dedication }
        let prefaces = input.items.filter { $0.kind == .preface }
        let afterwords = input.items.filter { $0.kind == .afterword }
        let bodyItems = input.items.filter {
            $0.kind != .titlePage && $0.kind != .dedication && $0.kind != .preface && $0.kind != .afterword
        }

        // First pass: layout without TOC to know how many TOC entries exist, then estimate TOC pages, then finalize.
        let rawEntriesCount = input.items.filter { $0.kind != .imageInsert && $0.kind != .blankPage }.count
        let entriesPerPage = max(6, Int((safeSize.height - baseStyle.topMargin - baseStyle.bottomMargin - 70) / 34))
        let estimatedTOCPages = rawEntriesCount > 0 ? max(1, Int(ceil(Double(rawEntriesCount) / Double(entriesPerPage)))) : 0

        let firstPass = buildPages(
            input: input,
            baseStyle: baseStyle,
            pageSize: safeSize,
            fontScale: readerPreferences.fontScale,
            dedications: dedications,
            prefaces: prefaces,
            bodyItems: bodyItems,
            afterwords: afterwords,
            tocPageCount: estimatedTOCPages,
            tocEntriesForRendering: [],
            labels: labels
        )

        let actualTOCPages = firstPass.tocEntries.isEmpty
            ? 0
            : max(1, Int(ceil(Double(firstPass.tocEntries.count) / Double(entriesPerPage))))

        let targetPass: PaginatedBook
        if actualTOCPages == estimatedTOCPages {
            targetPass = firstPass
        } else {
            targetPass = buildPages(
                input: input,
                baseStyle: baseStyle,
                pageSize: safeSize,
                fontScale: readerPreferences.fontScale,
                dedications: dedications,
                prefaces: prefaces,
                bodyItems: bodyItems,
                afterwords: afterwords,
                tocPageCount: actualTOCPages,
                tocEntriesForRendering: [],
                labels: labels
            )
        }

        let finalPages = injectTOCEntries(
            into: targetPass.pages,
            entries: targetPass.tocEntries,
            entriesPerPage: entriesPerPage,
            style: baseStyle
        )
        return PaginatedBook(trimSize: input.typesettingStyle.bookTrimSize, pages: finalPages, tocEntries: targetPass.tocEntries)
    }

    /// Splits arbitrary text into page-sized chunks using CoreText `CTFramesetter`, preserving all whitespace and newlines.
    public static func splitText(
        _ text: String,
        style: TypesettingStyle,
        availableSize: CGSize
    ) -> [String] {
        guard !text.isEmpty else { return [""] }
        let safeWidth = max(100, availableSize.width)
        let safeHeight = max(80, availableSize.height)

        let attributed = makeAttributedString(
            text,
            fontStyle: style.fontStyle,
            englishFontStyle: style.englishFontStyle,
            fontSize: style.fontSize,
            lineSpacing: style.lineSpacing,
            paragraphSpacing: style.paragraphSpacing,
            letterSpacing: style.letterSpacing,
            alignment: style.alignment
        )
        let framesetter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        let nsText = text as NSString
        let totalLength = nsText.length

        var chunks: [String] = []
        var location = 0

        while location < totalLength {
            let remainingRange = CFRange(location: location, length: 0)
            let path = CGPath(rect: CGRect(x: 0, y: 0, width: safeWidth, height: safeHeight), transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, remainingRange, path, nil)
            let visibleRange = CTFrameGetVisibleStringRange(frame)

            var length = max(1, visibleRange.length)
            let isLastChunk = (location + length >= totalLength)

            if !isLastChunk {
                // Stanza-aware break: if a blank line (\n\n) exists in the trailing 25% of the fitted range,
                // break right after that blank line so we don't split a stanza unnecessarily.
                let candidate = nsText.substring(with: NSRange(location: location, length: length))
                if let stanzaRange = candidate.range(of: "\n\n", options: .backwards) {
                    let prefixCount = candidate.distance(from: candidate.startIndex, to: stanzaRange.upperBound)
                    let utf16Prefix = String(candidate.prefix(prefixCount)).utf16.count
                    if utf16Prefix >= Int(Double(length) * 0.45) && utf16Prefix < length {
                        length = utf16Prefix
                    }
                }
            }

            let chunk = nsText.substring(with: NSRange(location: location, length: length))
            chunks.append(chunk)
            location += length
        }

        return chunks.isEmpty ? [""] : chunks
    }

    /// Measures the rendered height of text within `width` using CoreText.
    public static func measureTextHeight(
        _ text: String,
        style: TypesettingStyle,
        width: CGFloat
    ) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let attributed = makeAttributedString(
            text,
            fontStyle: style.fontStyle,
            englishFontStyle: style.englishFontStyle,
            fontSize: style.fontSize,
            lineSpacing: style.lineSpacing,
            paragraphSpacing: style.paragraphSpacing,
            letterSpacing: style.letterSpacing,
            alignment: style.alignment
        )
        let framesetter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        let suggested = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter,
            CFRange(location: 0, length: 0),
            nil,
            CGSize(width: max(100, width), height: CGFloat.greatestFiniteMagnitude),
            nil
        )
        return ceil(suggested.height)
    }

    // MARK: - Internal Layout Assembly

    private static func buildPages(
        input: PaginationBookInput,
        baseStyle: TypesettingStyle,
        pageSize: CGSize,
        fontScale: Double,
        dedications: [EditionItemSnapshot],
        prefaces: [EditionItemSnapshot],
        bodyItems: [EditionItemSnapshot],
        afterwords: [EditionItemSnapshot],
        tocPageCount: Int,
        tocEntriesForRendering: [PaginatedTOCEntry],
        labels: PaginationLabels
    ) -> PaginatedBook {
        var pages: [BookPage] = []
        var tocEntries: [PaginatedTOCEntry] = []
        var nextDisplayPageNumber = 1

        func appendPage(_ kind: BookPageKind, numbered: Bool, itemIDs: [UUID] = []) {
            let pageIndex = pages.count
            let num: Int? = numbered ? nextDisplayPageNumber : nil
            if numbered { nextDisplayPageNumber += 1 }
            pages.append(BookPage(id: pageIndex, pageNumber: num, kind: kind, itemIDs: itemIDs))
        }

        // 1. Cover
        appendPage(.cover, numbered: false)

        // 2. Title Page (扉页)
        appendPage(
            .titlePage(
                title: input.title.isEmpty ? labels.untitled : input.title,
                subtitle: input.subtitle,
                author: input.authorName,
                summary: input.summary
            ),
            numbered: false
        )

        // 3. Dedication (题赠)
        for item in dedications {
            let style = scaledStyle(item.typesettingOverride ?? input.typesettingStyle, by: fontScale)
            let startIdx = pages.count
            let startNum = nextDisplayPageNumber
            let title = item.title.isEmpty ? labels.dedication : item.title
            layoutLongMatter(
                kind: .dedication,
                itemId: item.id,
                title: title,
                text: item.textContent,
                style: style,
                pageSize: pageSize,
                append: appendPage
            )
            tocEntries.append(PaginatedTOCEntry(
                itemId: item.id,
                kind: .dedication,
                title: title,
                indentLevel: 0,
                pageIndex: startIdx,
                displayPageNumber: startNum
            ))
        }

        // 4. Preface (序言)
        for item in prefaces {
            let style = scaledStyle(item.typesettingOverride ?? input.typesettingStyle, by: fontScale)
            let startIdx = pages.count
            let startNum = nextDisplayPageNumber
            let title = item.title.isEmpty ? labels.preface : item.title
            layoutLongMatter(
                kind: .preface,
                itemId: item.id,
                title: title,
                text: item.textContent,
                style: style,
                pageSize: pageSize,
                append: appendPage
            )
            tocEntries.append(PaginatedTOCEntry(
                itemId: item.id,
                kind: .preface,
                title: title,
                indentLevel: 0,
                pageIndex: startIdx,
                displayPageNumber: startNum
            ))
        }

        // 5. Table of Contents placeholder pages
        for _ in 0..<tocPageCount {
            appendPage(.tableOfContents(entries: tocEntriesForRendering, style: baseStyle), numbered: false)
        }

        // 6. Body (Chapters, Poems, ImageInserts, BlankPages)
        var chapterCounter = 0
        var insideChapter = false

        var pendingSegments: [PoemPageSegment] = []
        var pendingItemIDs: [UUID] = []
        var pendingStyle: TypesettingStyle = baseStyle
        var remainingHeight: CGFloat = 0

        func flushPendingPoems() {
            guard !pendingSegments.isEmpty else { return }
            appendPage(.poem(segments: pendingSegments, style: pendingStyle), numbered: true, itemIDs: pendingItemIDs)
            pendingSegments = []
            pendingItemIDs = []
            remainingHeight = 0
        }

        for item in bodyItems {
            let itemStyle = scaledStyle(item.typesettingOverride ?? input.typesettingStyle, by: fontScale)
            let contentWidth = max(120, pageSize.width - itemStyle.leadingMargin - itemStyle.trailingMargin)
            let contentHeight = max(140, pageSize.height - itemStyle.topMargin - itemStyle.bottomMargin - (itemStyle.showPageNumbers ? 28 : 0))

            switch item.kind {
            case .chapter:
                flushPendingPoems()
                chapterCounter += 1
                insideChapter = true
                let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? labels.untitled
                    : item.title
                let startIdx = pages.count
                let startNum = nextDisplayPageNumber
                appendPage(.chapter(number: chapterCounter, title: title, style: itemStyle), numbered: true, itemIDs: [item.id])
                tocEntries.append(PaginatedTOCEntry(
                    itemId: item.id,
                    kind: .chapter,
                    title: title,
                    chapterNumber: chapterCounter,
                    indentLevel: 0,
                    pageIndex: startIdx,
                    displayPageNumber: startNum
                ))

            case .imageInsert:
                flushPendingPoems()
                appendPage(.imageInsert(title: item.title, imageData: item.imageData, style: itemStyle), numbered: true, itemIDs: [item.id])

            case .blankPage:
                flushPendingPoems()
                appendPage(.blankPage(style: itemStyle), numbered: false, itemIDs: [item.id])

            case .poem:
                let displayTitle = item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? labels.untitled
                    : item.title
                var epigraphParts: [String] = []
                if itemStyle.showThemePrompt, let theme = item.themeText, !theme.isEmpty {
                    epigraphParts.append("命题：\(theme)")
                }
                if !item.epigraph.isEmpty {
                    epigraphParts.append(item.epigraph)
                }
                let epigraph: String? = epigraphParts.isEmpty ? nil : epigraphParts.joined(separator: "\n")
                let footer: String? = {
                    if !item.location.isEmpty, let date = item.writtenAt {
                        return "\(date.formatted(date: .abbreviated, time: .omitted)) · \(item.location)"
                    }
                    return nil
                }()

                let headerHeight = itemStyle.titleFontSize * 1.4 + itemStyle.titleSpacing + (epigraph != nil ? 28 : 0)
                let footerHeight: CGFloat = footer != nil ? 28 : 0
                let bodyHeight = measureTextHeight(item.textContent, style: itemStyle, width: contentWidth)
                let totalPoemHeight = headerHeight + bodyHeight + footerHeight

                let canShareCurrentPage = !itemStyle.poemStartsOnNewPage
                    && !pendingSegments.isEmpty
                    && item.typesettingOverride == nil
                    && totalPoemHeight + 36 <= remainingHeight

                if canShareCurrentPage {
                    let startIdx = pages.count // will be flushed onto this page
                    let startNum = nextDisplayPageNumber
                    pendingSegments.append(PoemPageSegment(
                        poemItemId: item.id,
                        title: displayTitle,
                        epigraph: epigraph,
                        bodyChunk: item.textContent,
                        footer: footer,
                        isContinuation: false,
                        style: itemStyle
                    ))
                    pendingItemIDs.append(item.id)
                    remainingHeight -= (totalPoemHeight + 36)
                    tocEntries.append(PaginatedTOCEntry(
                        itemId: item.id,
                        kind: .poem,
                        title: displayTitle,
                        indentLevel: insideChapter ? 1 : 0,
                        pageIndex: startIdx,
                        displayPageNumber: startNum
                    ))
                } else {
                    flushPendingPoems()
                    let startIdx = pages.count
                    let startNum = nextDisplayPageNumber

                    let firstPageBodyHeight = max(80, contentHeight - headerHeight - footerHeight)
                    if bodyHeight <= firstPageBodyHeight {
                        let segment = PoemPageSegment(
                            poemItemId: item.id,
                            title: displayTitle,
                            epigraph: epigraph,
                            bodyChunk: item.textContent,
                            footer: footer,
                            isContinuation: false,
                            style: itemStyle
                        )
                        if itemStyle.poemStartsOnNewPage {
                            appendPage(.poem(segments: [segment], style: itemStyle), numbered: true, itemIDs: [item.id])
                        } else {
                            pendingSegments = [segment]
                            pendingItemIDs = [item.id]
                            pendingStyle = itemStyle
                            remainingHeight = contentHeight - totalPoemHeight - 36
                        }
                    } else {
                        // Multi-page poem: split with CoreText
                        let firstChunkResult = splitFirstAndRest(
                            item.textContent,
                            style: itemStyle,
                            firstHeight: firstPageBodyHeight,
                            continuationHeight: contentHeight,
                            width: contentWidth
                        )
                        for (idx, chunk) in firstChunkResult.enumerated() {
                            let isFirst = (idx == 0)
                            let isLast = (idx == firstChunkResult.count - 1)
                            let segment = PoemPageSegment(
                                poemItemId: item.id,
                                title: isFirst ? displayTitle : nil,
                                epigraph: isFirst ? epigraph : nil,
                                bodyChunk: chunk,
                                footer: isLast ? footer : nil,
                                isContinuation: !isFirst,
                                style: itemStyle
                            )
                            appendPage(.poem(segments: [segment], style: itemStyle), numbered: true, itemIDs: isFirst ? [item.id] : [])
                        }
                    }

                    tocEntries.append(PaginatedTOCEntry(
                        itemId: item.id,
                        kind: .poem,
                        title: displayTitle,
                        indentLevel: insideChapter ? 1 : 0,
                        pageIndex: startIdx,
                        displayPageNumber: startNum
                    ))
                }

            case .titlePage, .preface, .dedication, .afterword:
                break
            }
        }

        flushPendingPoems()

        // 7. Afterword (后记)
        for item in afterwords {
            let style = scaledStyle(item.typesettingOverride ?? input.typesettingStyle, by: fontScale)
            let startIdx = pages.count
            let startNum = nextDisplayPageNumber
            let title = item.title.isEmpty ? labels.afterword : item.title
            layoutLongMatter(
                kind: .afterword,
                itemId: item.id,
                title: title,
                text: item.textContent,
                style: style,
                pageSize: pageSize,
                append: appendPage
            )
            tocEntries.append(PaginatedTOCEntry(
                itemId: item.id,
                kind: .afterword,
                title: title,
                indentLevel: 0,
                pageIndex: startIdx,
                displayPageNumber: startNum
            ))
        }

        // 8. Back Cover (封底)
        appendPage(.backCover(title: input.title, author: input.authorName, note: input.coverStyle.backCoverNote), numbered: false)

        return PaginatedBook(trimSize: input.typesettingStyle.bookTrimSize, pages: pages, tocEntries: tocEntries)
    }

    private static func layoutLongMatter(
        kind: CollectionItemKind,
        itemId: UUID,
        title: String,
        text: String,
        style: TypesettingStyle,
        pageSize: CGSize,
        append: (BookPageKind, Bool, [UUID]) -> Void
    ) {
        let width = max(120, pageSize.width - style.leadingMargin - style.trailingMargin)
        let fullHeight = max(140, pageSize.height - style.topMargin - style.bottomMargin - (style.showPageNumbers ? 28 : 0))
        let firstHeight = max(80, fullHeight - (style.titleFontSize * 1.4 + style.titleSpacing))

        let chunks = splitFirstAndRest(text, style: style, firstHeight: firstHeight, continuationHeight: fullHeight, width: width)
        for (idx, chunk) in chunks.enumerated() {
            let isFirst = (idx == 0)
            append(
                .frontMatter(
                    kind: kind,
                    title: isFirst ? title : nil,
                    textChunk: chunk,
                    isContinuation: !isFirst,
                    style: style
                ),
                true,
                isFirst ? [itemId] : []
            )
        }
    }

    private static func splitFirstAndRest(
        _ text: String,
        style: TypesettingStyle,
        firstHeight: CGFloat,
        continuationHeight: CGFloat,
        width: CGFloat
    ) -> [String] {
        guard !text.isEmpty else { return [""] }
        let firstChunks = splitText(text, style: style, availableSize: CGSize(width: width, height: firstHeight))
        guard let first = firstChunks.first else { return [""] }
        if firstChunks.count == 1 {
            return [first]
        }
        let nsText = text as NSString
        let firstLen = (first as NSString).length
        let remainder = nsText.substring(from: firstLen)
        let restChunks = splitText(remainder, style: style, availableSize: CGSize(width: width, height: continuationHeight))
        return [first] + restChunks
    }

    private static func injectTOCEntries(
        into pages: [BookPage],
        entries: [PaginatedTOCEntry],
        entriesPerPage: Int,
        style: TypesettingStyle
    ) -> [BookPage] {
        var result = pages
        let tocIndices = pages.indices.filter {
            if case .tableOfContents = pages[$0].kind { return true }
            return false
        }
        for (offset, pageIdx) in tocIndices.enumerated() {
            let start = offset * entriesPerPage
            let end = min(entries.count, start + entriesPerPage)
            let slice = start < end ? Array(entries[start..<end]) : []
            let existing = pages[pageIdx]
            result[pageIdx] = BookPage(
                id: existing.id,
                pageNumber: existing.pageNumber,
                kind: .tableOfContents(entries: slice, style: style),
                itemIDs: existing.itemIDs
            )
        }
        return result
    }

    private static func scaledStyle(_ style: TypesettingStyle, by scale: Double) -> TypesettingStyle {
        guard scale != 1.0 else { return style }
        var copy = style
        copy.fontSize = max(12, min(30, style.fontSize * scale))
        copy.titleFontSize = max(16, min(38, style.titleFontSize * scale))
        copy.lineSpacing = style.lineSpacing * scale
        return copy
    }

    private static func makeAttributedString(
        _ text: String,
        fontStyle: FolioFontStyle,
        englishFontStyle: FolioFontStyle = .systemSerif,
        fontSize: Double,
        lineSpacing: Double,
        paragraphSpacing: Double = 0,
        letterSpacing: Double,
        alignment: FolioTextAlignment
    ) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        paragraph.paragraphSpacing = paragraphSpacing
        switch alignment {
        case .leading: paragraph.alignment = .left
        case .center: paragraph.alignment = .center
        case .trailing: paragraph.alignment = .right
        }

        let cjkFont = platformFont(fontStyle, size: fontSize)
        let latinFont = platformFont(englishFontStyle, size: fontSize)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: cjkFont,
            .paragraphStyle: paragraph,
            .kern: letterSpacing
        ]
        let mutable = NSMutableAttributedString(string: text, attributes: attributes)

        // Apply distinct English/Latin font to ASCII word runs when different from CJK font
        if englishFontStyle != fontStyle {
            let ns = text as NSString
            let regex = try? NSRegularExpression(pattern: "[A-Za-z0-9]+(?:[\\s'-][A-Za-z0-9]+)*")
            regex?.enumerateMatches(in: text, range: NSRange(location: 0, length: ns.length)) { match, _, _ in
                if let range = match?.range {
                    mutable.addAttribute(.font, value: latinFont, range: range)
                }
            }
        }
        return mutable
    }

    private static func platformFont(_ style: FolioFontStyle, size: Double) -> Any {
        #if canImport(UIKit)
        switch style {
        case .songti:
            return FolioTheme.firstAvailableFont(candidates: ["Songti SC", "STSongti-SC-Regular", "Songti TC"]).flatMap { UIFont(name: $0, size: size) }
                ?? UIFont(descriptor: UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body).withDesign(.serif) ?? UIFontDescriptor(), size: size)
        case .heiti:
            return FolioTheme.firstAvailableFont(candidates: ["PingFangSC-Regular", "PingFang SC", "Heiti SC"]).flatMap { UIFont(name: $0, size: size) }
                ?? UIFont.systemFont(ofSize: size)
        case .kaiti:
            return FolioTheme.firstAvailableFont(candidates: ["Kaiti SC", "STKaitiSC-Regular"]).flatMap { UIFont(name: $0, size: size) }
                ?? UIFont(descriptor: UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body).withDesign(.serif) ?? UIFontDescriptor(), size: size)
        case .systemSerif:
            return UIFont(descriptor: UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body).withDesign(.serif) ?? UIFontDescriptor(), size: size)
        case .systemSans:
            return UIFont.systemFont(ofSize: size)
        }
        #elseif canImport(AppKit)
        switch style {
        case .songti:
            return FolioTheme.firstAvailableFont(candidates: ["Songti SC", "STSongti-SC-Regular", "Songti TC"]).flatMap { NSFont(name: $0, size: size) }
                ?? NSFont.systemFont(ofSize: size)
        case .heiti:
            return FolioTheme.firstAvailableFont(candidates: ["PingFangSC-Regular", "PingFang SC", "Heiti SC"]).flatMap { NSFont(name: $0, size: size) }
                ?? NSFont.systemFont(ofSize: size)
        case .kaiti:
            return FolioTheme.firstAvailableFont(candidates: ["Kaiti SC", "STKaitiSC-Regular"]).flatMap { NSFont(name: $0, size: size) }
                ?? NSFont.systemFont(ofSize: size)
        case .systemSerif, .systemSans:
            return NSFont.systemFont(ofSize: size)
        }
        #else
        return CTFontCreateWithName("Helvetica" as CFString, size, nil)
        #endif
    }
}
