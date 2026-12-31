import Foundation
import CoreGraphics
import CoreText
import ImageIO
import PDFKit
import SwiftData
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public enum PDFPageSizePreset: Equatable, Sendable {
    case a5
    case a4
    case custom(width: Double, height: Double)

    public var size: CGSize {
        switch self {
        case .a5: return CGSize(width: 420, height: 595)
        case .a4: return CGSize(width: 595, height: 842)
        case .custom(let w, let h): return CGSize(width: max(260, w), height: max(360, h))
        }
    }
}

public enum PDFExportError: Error, LocalizedError, Sendable {
    case cancelled
    case contextCreationFailed
    case writeFailed

    public var errorDescription: String? {
        switch self {
        case .cancelled: return "Export was cancelled."
        case .contextCreationFailed: return "Failed to create PDF graphics context."
        case .writeFailed: return "Failed to save PDF file."
        }
    }
}

public struct PDFExportResult: Sendable {
    public let fileURL: URL
    public let pageCount: Int
    public let fileSizeBytes: Int64

    public init(fileURL: URL, pageCount: Int, fileSizeBytes: Int64) {
        self.fileURL = fileURL
        self.pageCount = pageCount
        self.fileSizeBytes = fileSizeBytes
    }
}

/// Generates vector PDF books with selectable, searchable CoreText text, reusing `PaginationEngine`.
public enum PDFExportService {
    /// Removes temporary exported PDFs/images older than `maxAge` (default 24 hours) to keep disk usage clean.
    public static func cleanupTemporaryExports(olderThan maxAge: TimeInterval = 86_400) {
        let exportDir = FileManager.default.temporaryDirectory.appendingPathComponent("FolioExports", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: exportDir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let cutoff = Date().addingTimeInterval(-maxAge)
        for url in files {
            if let values = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
               let modified = values.contentModificationDate,
               modified < cutoff {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    @MainActor
    public static func exportPDF(
        input: PaginationBookInput,
        fileName: String,
        pageSizePreset: PDFPageSizePreset = .a5,
        labels: PaginationLabels = PaginationLabels(),
        coverImageProvider: ((CGSize) -> CGImage?)? = nil,
        progress: ((Double) -> Void)? = nil,
        recordKind: ExportKind = .pdfCollection,
        in context: ModelContext? = nil
    ) async throws -> PDFExportResult {
        let pageSize = pageSizePreset.size
        let paginated = PaginationEngine.paginate(
            input: input,
            pageSize: pageSize,
            readerPreferences: .default,
            labels: labels
        )

        let exportDir = FileManager.default.temporaryDirectory.appendingPathComponent("FolioExports", isDirectory: true)
        try FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)
        let sanitizedName = fileName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        let finalFileName = sanitizedName.hasSuffix(".pdf") ? sanitizedName : "\(sanitizedName).pdf"
        let outputURL = exportDir.appendingPathComponent(finalFileName)
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        var mediaBox = CGRect(origin: .zero, size: pageSize)
        let auxInfo: [CFString: Any] = [
            kCGPDFContextTitle: input.title.isEmpty ? labels.untitled : input.title,
            kCGPDFContextAuthor: input.authorName,
            kCGPDFContextCreator: "Folio (成册)"
        ]

        guard let pdfContext = CGContext(outputURL as CFURL, mediaBox: &mediaBox, auxInfo as CFDictionary) else {
            throw PDFExportError.contextCreationFailed
        }

        let total = max(1, paginated.pages.count)
        for (idx, page) in paginated.pages.enumerated() {
            if Task.isCancelled {
                pdfContext.closePDF()
                try? FileManager.default.removeItem(at: outputURL)
                throw PDFExportError.cancelled
            }

            pdfContext.beginPDFPage(nil)
            drawPage(
                page,
                in: pdfContext,
                pageSize: pageSize,
                input: input,
                labels: labels,
                coverImageProvider: coverImageProvider
            )
            // Register named PDF destinations for every item on this page so TOC rows are clickable
            for itemID in page.itemIDs {
                pdfContext.addDestination(itemID.uuidString as CFString, at: CGPoint(x: 0, y: pageSize.height))
            }
            pdfContext.endPDFPage()

            progress?(Double(idx + 1) / Double(total))
            await Task.yield()
        }

        pdfContext.closePDF()

        let attrs = try FileManager.default.attributesOfItem(atPath: outputURL.path)
        let fileSize = (attrs[.size] as? NSNumber)?.int64Value ?? 0

        if let context {
            let record = ExportRecord(
                kind: recordKind,
                title: input.title.isEmpty ? labels.untitled : input.title,
                fileName: finalFileName,
                fileSizeBytes: fileSize
            )
            context.insert(record)
            try? context.save()
        }

        return PDFExportResult(
            fileURL: outputURL,
            pageCount: paginated.pages.count,
            fileSizeBytes: fileSize
        )
    }

    // MARK: - CoreGraphics + CoreText Page Drawing

    @MainActor
    private static func drawPage(
        _ page: BookPage,
        in ctx: CGContext,
        pageSize: CGSize,
        input: PaginationBookInput,
        labels: PaginationLabels,
        coverImageProvider: ((CGSize) -> CGImage?)?
    ) {
        let fullRect = CGRect(origin: .zero, size: pageSize)

        switch page.kind {
        case .cover:
            fillRect(fullRect, hex: input.coverStyle.backgroundColorHex, in: ctx)
            if let cgImage = coverImageProvider?(pageSize) {
                ctx.draw(cgImage, in: fullRect)
            } else {
                // Vector fallback cover
                let title = input.title.isEmpty ? labels.untitled : input.title
                drawText(
                    title,
                    in: CGRect(x: 40, y: pageSize.height * 0.45, width: pageSize.width - 80, height: 120),
                    ctx: ctx,
                    fontStyle: input.coverStyle.fontStyle,
                    fontSize: input.coverStyle.titleFontSize,
                    lineSpacing: 8,
                    letterSpacing: input.coverStyle.letterSpacing,
                    alignment: input.coverStyle.textAlignment,
                    colorHex: input.coverStyle.textColorHex
                )
                if !input.authorName.isEmpty {
                    drawText(
                        input.authorName,
                        in: CGRect(x: 40, y: pageSize.height * 0.35, width: pageSize.width - 80, height: 40),
                        ctx: ctx,
                        fontStyle: input.coverStyle.fontStyle,
                        fontSize: input.coverStyle.authorFontSize,
                        lineSpacing: 4,
                        letterSpacing: 1,
                        alignment: input.coverStyle.textAlignment,
                        colorHex: input.coverStyle.textColorHex
                    )
                }
            }

        case let .titlePage(title, subtitle, author, summary):
            fillRect(fullRect, hex: input.typesettingStyle.paperColorHex, in: ctx)
            let margin = input.typesettingStyle.leadingMargin
            let width = pageSize.width - margin * 2
            drawText(
                title,
                in: CGRect(x: margin, y: pageSize.height * 0.52, width: width, height: 90),
                ctx: ctx,
                fontStyle: input.typesettingStyle.fontStyle,
                fontSize: 28,
                lineSpacing: 8,
                letterSpacing: 1,
                alignment: .center,
                colorHex: input.typesettingStyle.textColorHex
            )
            if !subtitle.isEmpty {
                drawText(
                    subtitle,
                    in: CGRect(x: margin, y: pageSize.height * 0.45, width: width, height: 50),
                    ctx: ctx,
                    fontStyle: input.typesettingStyle.fontStyle,
                    fontSize: 15,
                    lineSpacing: 5,
                    letterSpacing: 0.5,
                    alignment: .center,
                    colorHex: input.typesettingStyle.textColorHex
                )
            }
            if !author.isEmpty {
                drawText(
                    author,
                    in: CGRect(x: margin, y: pageSize.height * 0.36, width: width, height: 40),
                    ctx: ctx,
                    fontStyle: input.typesettingStyle.fontStyle,
                    fontSize: 14,
                    lineSpacing: 4,
                    letterSpacing: 0.5,
                    alignment: .center,
                    colorHex: input.typesettingStyle.textColorHex
                )
            }
            if !summary.isEmpty {
                drawText(
                    summary,
                    in: CGRect(x: margin + 16, y: pageSize.height * 0.16, width: width - 32, height: 110),
                    ctx: ctx,
                    fontStyle: input.typesettingStyle.fontStyle,
                    fontSize: 12,
                    lineSpacing: 5,
                    letterSpacing: 0.2,
                    alignment: .center,
                    colorHex: input.typesettingStyle.textColorHex
                )
            }

        case let .frontMatter(_, title, textChunk, _, style):
            fillRect(fullRect, hex: style.paperColorHex, in: ctx)
            let contentWidth = pageSize.width - style.leadingMargin - style.trailingMargin
            var topY = pageSize.height - style.topMargin
            if let title {
                let titleHeight = style.titleFontSize * 1.6
                drawText(
                    title,
                    in: CGRect(x: style.leadingMargin, y: topY - titleHeight, width: contentWidth, height: titleHeight),
                    ctx: ctx,
                    fontStyle: style.fontStyle,
                    fontSize: style.titleFontSize,
                    lineSpacing: 4,
                    letterSpacing: 0.5,
                    alignment: style.alignment,
                    colorHex: style.textColorHex
                )
                topY -= (titleHeight + style.titleSpacing)
            }
            let bodyHeight = max(60, topY - style.bottomMargin - 24)
            drawText(
                textChunk,
                in: CGRect(x: style.leadingMargin, y: style.bottomMargin + 24, width: contentWidth, height: bodyHeight),
                ctx: ctx,
                fontStyle: style.fontStyle,
                fontSize: style.fontSize,
                lineSpacing: style.lineSpacing,
                letterSpacing: style.letterSpacing,
                alignment: style.alignment,
                colorHex: style.textColorHex
            )
            drawPageNumber(page.pageNumber, style: style, pageSize: pageSize, in: ctx)

        case let .tableOfContents(entries, style):
            fillRect(fullRect, hex: style.paperColorHex, in: ctx)
            let contentWidth = pageSize.width - style.leadingMargin - style.trailingMargin
            var cursorY = pageSize.height - style.topMargin
            let headerH = style.titleFontSize * 1.5
            drawText(
                labels.tableOfContents,
                in: CGRect(x: style.leadingMargin, y: cursorY - headerH, width: contentWidth, height: headerH),
                ctx: ctx,
                fontStyle: style.fontStyle,
                fontSize: style.titleFontSize,
                lineSpacing: 4,
                letterSpacing: 0.5,
                alignment: .leading,
                colorHex: style.textColorHex
            )
            cursorY -= (headerH + 18)

            for entry in entries {
                if cursorY < style.bottomMargin + 24 { break }
                let rowH: CGFloat = 26
                let indent = CGFloat(entry.indentLevel) * 18
                let titleText: String
                if entry.kind == .chapter, let num = entry.chapterNumber {
                    titleText = String(format: labels.chapterFormat, num, entry.title)
                } else {
                    titleText = entry.title
                }
                drawText(
                    titleText,
                    in: CGRect(x: style.leadingMargin + indent, y: cursorY - rowH, width: contentWidth - indent - 44, height: rowH),
                    ctx: ctx,
                    fontStyle: style.fontStyle,
                    fontSize: entry.kind == .chapter ? 15 : 13.5,
                    lineSpacing: 2,
                    letterSpacing: 0.3,
                    alignment: .leading,
                    colorHex: style.textColorHex
                )
                drawText(
                    "\(entry.displayPageNumber)",
                    in: CGRect(x: pageSize.width - style.trailingMargin - 40, y: cursorY - rowH, width: 40, height: rowH),
                    ctx: ctx,
                    fontStyle: .systemSans,
                    fontSize: 12,
                    lineSpacing: 2,
                    letterSpacing: 0,
                    alignment: .trailing,
                    colorHex: style.textColorHex
                )
                let rowRect = CGRect(x: style.leadingMargin, y: cursorY - rowH, width: contentWidth, height: rowH)
                ctx.setDestination(entry.itemId.uuidString as CFString, for: rowRect)
                cursorY -= 30
            }

        case let .chapter(number, title, style):
            fillRect(fullRect, hex: style.paperColorHex, in: ctx)
            let contentWidth = pageSize.width - style.leadingMargin - style.trailingMargin
            let chapterText = String(format: labels.chapterFormat, number, title)
            drawText(
                chapterText,
                in: CGRect(x: style.leadingMargin, y: pageSize.height * 0.48, width: contentWidth, height: 80),
                ctx: ctx,
                fontStyle: style.fontStyle,
                fontSize: style.titleFontSize + 2,
                lineSpacing: 6,
                letterSpacing: 1,
                alignment: .center,
                colorHex: style.textColorHex
            )
            drawPageNumber(page.pageNumber, style: style, pageSize: pageSize, in: ctx)

        case let .poem(segments, style):
            fillRect(fullRect, hex: style.paperColorHex, in: ctx)
            let contentWidth = pageSize.width - style.leadingMargin - style.trailingMargin
            var topY = pageSize.height - style.topMargin
            let minBottomY = style.bottomMargin + (style.showPageNumbers ? 24 : 0)

            for segment in segments {
                let s = segment.style
                if let title = segment.title {
                    let titleH = min(80, s.titleFontSize * 2.2)
                    drawText(
                        title,
                        in: CGRect(x: s.leadingMargin, y: topY - titleH, width: contentWidth, height: titleH),
                        ctx: ctx,
                        fontStyle: s.fontStyle,
                        fontSize: s.titleFontSize,
                        lineSpacing: 4,
                        letterSpacing: 0.5,
                        alignment: s.alignment,
                        colorHex: s.textColorHex
                    )
                    let usedTitleH = PaginationEngine.measureTextHeight(title, style: TypesettingStyle(fontStyle: s.fontStyle, fontSize: s.titleFontSize, lineSpacing: 4, letterSpacing: 0.5, alignment: s.alignment), width: contentWidth)
                    topY -= (usedTitleH + (segment.epigraph == nil ? s.titleSpacing : 10))
                }

                if let epigraph = segment.epigraph {
                    let epiH: CGFloat = 28
                    drawText(
                        epigraph,
                        in: CGRect(x: s.leadingMargin, y: topY - epiH, width: contentWidth, height: epiH),
                        ctx: ctx,
                        fontStyle: s.fontStyle,
                        fontSize: max(12, s.fontSize - 3),
                        lineSpacing: 4,
                        letterSpacing: 0.2,
                        alignment: s.alignment,
                        colorHex: s.textColorHex
                    )
                    topY -= (epiH + s.titleSpacing)
                }

                let neededBodyH = PaginationEngine.measureTextHeight(segment.bodyChunk, style: s, width: contentWidth)
                let availH = max(40, topY - minBottomY)
                let drawH = min(availH, max(40, neededBodyH + 8))
                drawText(
                    segment.bodyChunk,
                    in: CGRect(x: s.leadingMargin, y: topY - drawH, width: contentWidth, height: drawH),
                    ctx: ctx,
                    fontStyle: s.fontStyle,
                    fontSize: s.fontSize,
                    lineSpacing: s.lineSpacing,
                    letterSpacing: s.letterSpacing,
                    alignment: s.alignment,
                    colorHex: s.textColorHex
                )
                topY -= (drawH + 14)

                if let footer = segment.footer, topY - 24 >= minBottomY {
                    drawText(
                        footer,
                        in: CGRect(x: s.leadingMargin, y: topY - 22, width: contentWidth, height: 22),
                        ctx: ctx,
                        fontStyle: s.fontStyle,
                        fontSize: max(11, s.fontSize - 5),
                        lineSpacing: 2,
                        letterSpacing: 0.2,
                        alignment: s.alignment,
                        colorHex: s.textColorHex
                    )
                    topY -= 32
                }
            }
            drawPageNumber(page.pageNumber, style: style, pageSize: pageSize, in: ctx)

        case let .imageInsert(title, imageData, style):
            fillRect(fullRect, hex: style.paperColorHex, in: ctx)
            let contentWidth = pageSize.width - style.leadingMargin - style.trailingMargin
            if let imageData,
               let source = CGImageSourceCreateWithData(imageData as CFData, nil),
               let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                let maxRect = CGRect(
                    x: style.leadingMargin,
                    y: style.bottomMargin + 60,
                    width: contentWidth,
                    height: pageSize.height - style.topMargin - style.bottomMargin - 80
                )
                let fitted = aspectFitRect(imageSize: CGSize(width: cgImage.width, height: cgImage.height), in: maxRect)
                ctx.draw(cgImage, in: fitted)
            }
            if !title.isEmpty {
                drawText(
                    title,
                    in: CGRect(x: style.leadingMargin, y: style.bottomMargin + 22, width: contentWidth, height: 28),
                    ctx: ctx,
                    fontStyle: style.fontStyle,
                    fontSize: 12,
                    lineSpacing: 3,
                    letterSpacing: 0.3,
                    alignment: .center,
                    colorHex: style.textColorHex
                )
            }
            drawPageNumber(page.pageNumber, style: style, pageSize: pageSize, in: ctx)

        case let .blankPage(style):
            fillRect(fullRect, hex: style.paperColorHex, in: ctx)

        case let .backCover(title, author, note):
            fillRect(fullRect, hex: input.typesettingStyle.paperColorHex, in: ctx)
            let margin = input.typesettingStyle.leadingMargin
            let width = pageSize.width - margin * 2
            if !note.isEmpty {
                drawText(
                    note,
                    in: CGRect(x: margin + 20, y: pageSize.height * 0.54, width: width - 40, height: 80),
                    ctx: ctx,
                    fontStyle: input.typesettingStyle.fontStyle,
                    fontSize: 12,
                    lineSpacing: 5,
                    letterSpacing: 0.4,
                    alignment: .center,
                    colorHex: input.typesettingStyle.textColorHex
                )
            }
            if !title.isEmpty {
                drawText(
                    title,
                    in: CGRect(x: margin, y: pageSize.height * 0.48, width: width, height: 40),
                    ctx: ctx,
                    fontStyle: input.typesettingStyle.fontStyle,
                    fontSize: 14,
                    lineSpacing: 4,
                    letterSpacing: 0.5,
                    alignment: .center,
                    colorHex: input.typesettingStyle.textColorHex
                )
            }
            if !author.isEmpty {
                drawText(
                    author,
                    in: CGRect(x: margin, y: pageSize.height * 0.42, width: width, height: 30),
                    ctx: ctx,
                    fontStyle: input.typesettingStyle.fontStyle,
                    fontSize: 12,
                    lineSpacing: 4,
                    letterSpacing: 0.5,
                    alignment: .center,
                    colorHex: input.typesettingStyle.textColorHex
                )
            }
        }
    }

    private static func drawPageNumber(
        _ number: Int?,
        style: TypesettingStyle,
        pageSize: CGSize,
        in ctx: CGContext
    ) {
        guard style.showPageNumbers, let number else { return }
        let rect: CGRect
        let align: FolioTextAlignment
        switch style.pageNumberPosition {
        case .bottomCenter:
            rect = CGRect(x: style.leadingMargin, y: max(12, style.bottomMargin - 24), width: pageSize.width - style.leadingMargin - style.trailingMargin, height: 20)
            align = .center
        case .bottomTrailing:
            rect = CGRect(x: style.leadingMargin, y: max(12, style.bottomMargin - 24), width: pageSize.width - style.leadingMargin - style.trailingMargin, height: 20)
            align = .trailing
        case .topTrailing:
            rect = CGRect(x: style.leadingMargin, y: pageSize.height - max(18, style.topMargin - 24), width: pageSize.width - style.leadingMargin - style.trailingMargin, height: 20)
            align = .trailing
        }
        drawText(
            style.pageNumberStyle.format(number),
            in: rect,
            ctx: ctx,
            fontStyle: .systemSans,
            fontSize: 10.5,
            lineSpacing: 2,
            letterSpacing: 0,
            alignment: align,
            colorHex: style.textColorHex
        )
    }

    private static func drawText(
        _ text: String,
        in rect: CGRect,
        ctx: CGContext,
        fontStyle: FolioFontStyle,
        fontSize: Double,
        lineSpacing: Double,
        letterSpacing: Double,
        alignment: FolioTextAlignment,
        colorHex: String
    ) {
        guard !text.isEmpty, rect.width > 0, rect.height > 0 else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        switch alignment {
        case .leading: paragraph.alignment = .left
        case .center: paragraph.alignment = .center
        case .trailing: paragraph.alignment = .right
        }

        let cgColor = cgColorFromHex(colorHex)
        let font = platformFont(fontStyle, size: fontSize)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .paragraphStyle: paragraph,
            .kern: letterSpacing,
            .foregroundColor: cgColor
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let framesetter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        let path = CGPath(rect: rect, transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), path, nil)

        ctx.saveGState()
        ctx.textMatrix = .identity
        CTFrameDraw(frame, ctx)
        ctx.restoreGState()
    }

    private static func fillRect(_ rect: CGRect, hex: String, in ctx: CGContext) {
        ctx.saveGState()
        ctx.setFillColor(cgColorFromHex(hex))
        ctx.fill(rect)
        ctx.restoreGState()
    }

    private static func aspectFitRect(imageSize: CGSize, in bounds: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return bounds }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(
            x: bounds.midX - w / 2,
            y: bounds.midY - h / 2,
            width: w,
            height: h
        )
    }

    private static func cgColorFromHex(_ hex: String) -> CGColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: CGFloat
        if cleaned.count == 6 {
            r = CGFloat((int >> 16) & 0xFF) / 255.0
            g = CGFloat((int >> 8) & 0xFF) / 255.0
            b = CGFloat(int & 0xFF) / 255.0
        } else {
            (r, g, b) = (0.12, 0.11, 0.10)
        }
        return CGColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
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
