import Foundation
import CoreGraphics
import ImageIO
import SwiftData
import UniformTypeIdentifiers

public struct EPUBExportResult: Sendable {
    public let fileURL: URL
    public let chapterCount: Int
    public let fileSizeBytes: Int64

    public init(fileURL: URL, chapterCount: Int, fileSizeBytes: Int64) {
        self.fileURL = fileURL
        self.chapterCount = chapterCount
        self.fileSizeBytes = fileSizeBytes
    }
}

/// Generates standard EPUB 3.0 (.epub) packages with zero third-party dependencies.
public enum EPUBExportService {
    @MainActor
    public static func exportEPUB(
        input: PaginationBookInput,
        fileName: String,
        labels: PaginationLabels = PaginationLabels(),
        coverPNGData: Data? = nil,
        progress: ((Double) -> Void)? = nil,
        in context: ModelContext? = nil
    ) async throws -> EPUBExportResult {
        let exportDir = FileManager.default.temporaryDirectory.appendingPathComponent("FolioExports", isDirectory: true)
        try FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)
        let sanitizedName = fileName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        let finalFileName = sanitizedName.hasSuffix(".epub") ? sanitizedName : "\(sanitizedName).epub"
        let outputURL = exportDir.appendingPathComponent(finalFileName)
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        let bookID = "urn:uuid:\(UUID().uuidString)"
        let title = input.title.isEmpty ? labels.untitled : input.title
        let author = input.authorName.isEmpty ? "Folio" : input.authorName
        let style = input.typesettingStyle

        var entries: [(path: String, data: Data)] = []
        // 1. mimetype MUST be the first entry, uncompressed
        entries.append(("mimetype", Data("application/epub+zip".utf8)))
        // 2. container.xml
        let containerXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
          <rootfiles>
            <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
          </rootfiles>
        </container>
        """
        entries.append(("META-INF/container.xml", Data(containerXML.utf8)))

        // 3. Stylesheet preserving poetry line breaks, blank lines, and indentation
        let css = makeCSS(style: style)
        entries.append(("OEBPS/styles.css", Data(css.utf8)))

        var manifestItems: [String] = [
            "<item id=\"css\" href=\"styles.css\" media-type=\"text/css\"/>",
            "<item id=\"nav\" href=\"nav.xhtml\" media-type=\"application/xhtml+xml\" properties=\"nav\"/>"
        ]
        var spineItems: [String] = []
        var navLinks: [(href: String, label: String, indent: Int)] = []

        // Cover
        if let coverPNGData {
            entries.append(("OEBPS/images/cover.png", coverPNGData))
            manifestItems.append("<item id=\"cover-img\" href=\"images/cover.png\" media-type=\"image/png\" properties=\"cover-image\"/>")
        }
        let coverXHTML = makeCoverXHTML(title: title, subtitle: input.subtitle, author: author, hasCoverImage: coverPNGData != nil)
        entries.append(("OEBPS/cover.xhtml", Data(coverXHTML.utf8)))
        manifestItems.append("<item id=\"cover\" href=\"cover.xhtml\" media-type=\"application/xhtml+xml\"/>")
        spineItems.append("<itemref idref=\"cover\"/>")

        // Content items
        var chapterIndex = 0
        let total = max(1, input.items.count)
        for (idx, item) in input.items.enumerated() {
            if Task.isCancelled { throw PDFExportError.cancelled }
            let itemID = "sec-\(idx + 1)"
            let href = "\(itemID).xhtml"

            switch item.kind {
            case .chapter:
                chapterIndex += 1
                let chTitle = item.title.isEmpty ? labels.untitled : item.title
                let fullTitle = String(format: labels.chapterFormat, chapterIndex, chTitle)
                let html = makeSimpleXHTML(title: fullTitle, bodyHTML: "<h1 class=\"chapter\">\(escapeHTML(fullTitle))</h1>")
                entries.append(("OEBPS/\(href)", Data(html.utf8)))
                manifestItems.append("<item id=\"\(itemID)\" href=\"\(href)\" media-type=\"application/xhtml+xml\"/>")
                spineItems.append("<itemref idref=\"\(itemID)\"/>")
                navLinks.append((href, fullTitle, 0))

            case .poem:
                let pTitle = item.title.isEmpty ? labels.untitled : item.title
                var body = "<h2 class=\"poem-title\">\(escapeHTML(pTitle))</h2>"
                let effectiveStyle = item.typesettingOverride ?? input.typesettingStyle
                if effectiveStyle.showThemePrompt, let theme = item.themeText, !theme.isEmpty {
                    body += "<p class=\"epigraph\">命题：\(escapeHTML(theme))</p>"
                }
                if !item.epigraph.isEmpty {
                    body += "<p class=\"epigraph\">\(escapeHTML(item.epigraph))</p>"
                }
                body += "<div class=\"verse\">\(escapeHTML(item.textContent))</div>"
                if !item.location.isEmpty {
                    body += "<p class=\"meta\">\(escapeHTML(item.location))</p>"
                }
                let html = makeSimpleXHTML(title: pTitle, bodyHTML: body)
                entries.append(("OEBPS/\(href)", Data(html.utf8)))
                manifestItems.append("<item id=\"\(itemID)\" href=\"\(href)\" media-type=\"application/xhtml+xml\"/>")
                spineItems.append("<itemref idref=\"\(itemID)\"/>")
                navLinks.append((href, pTitle, chapterIndex > 0 ? 1 : 0))

            case .titlePage, .preface, .dedication, .afterword:
                let secTitle = item.title.isEmpty ? labelForKind(item.kind, labels: labels) : item.title
                let body = "<h2 class=\"section-title\">\(escapeHTML(secTitle))</h2><div class=\"prose\">\(escapeHTML(item.textContent))</div>"
                let html = makeSimpleXHTML(title: secTitle, bodyHTML: body)
                entries.append(("OEBPS/\(href)", Data(html.utf8)))
                manifestItems.append("<item id=\"\(itemID)\" href=\"\(href)\" media-type=\"application/xhtml+xml\"/>")
                spineItems.append("<itemref idref=\"\(itemID)\"/>")
                if item.kind != .titlePage {
                    navLinks.append((href, secTitle, 0))
                }

            case .imageInsert:
                var body = ""
                if let imgData = item.imageData {
                    let imgHref = "images/insert-\(idx + 1).png"
                    entries.append(("OEBPS/\(imgHref)", imgData))
                    manifestItems.append("<item id=\"img-\(idx + 1)\" href=\"\(imgHref)\" media-type=\"image/png\"/>")
                    body += "<div class=\"image-wrap\"><img src=\"\(imgHref)\" alt=\"\(escapeHTML(item.title))\"/></div>"
                }
                if !item.title.isEmpty {
                    body += "<p class=\"caption\">\(escapeHTML(item.title))</p>"
                }
                let html = makeSimpleXHTML(title: item.title, bodyHTML: body)
                entries.append(("OEBPS/\(href)", Data(html.utf8)))
                manifestItems.append("<item id=\"\(itemID)\" href=\"\(href)\" media-type=\"application/xhtml+xml\"/>")
                spineItems.append("<itemref idref=\"\(itemID)\"/>")

            case .blankPage:
                let html = makeSimpleXHTML(title: "", bodyHTML: "<div class=\"blank\">&nbsp;</div>")
                entries.append(("OEBPS/\(href)", Data(html.utf8)))
                manifestItems.append("<item id=\"\(itemID)\" href=\"\(href)\" media-type=\"application/xhtml+xml\"/>")
                spineItems.append("<itemref idref=\"\(itemID)\"/>")
            }

            progress?(Double(idx + 1) / Double(total))
            await Task.yield()
        }

        // nav.xhtml (EPUB 3 TOC)
        let navXHTML = makeNavXHTML(tocTitle: labels.tableOfContents, links: navLinks)
        entries.append(("OEBPS/nav.xhtml", Data(navXHTML.utf8)))

        // content.opf
        let opf = makeContentOPF(
            bookID: bookID,
            title: title,
            author: author,
            manifestItems: manifestItems,
            spineItems: spineItems
        )
        entries.append(("OEBPS/content.opf", Data(opf.utf8)))

        let zipData = SimpleZipBuilder.buildArchive(entries: entries)
        try zipData.write(to: outputURL, options: .atomic)

        if let context {
            let record = ExportRecord(
                kind: .epubCollection,
                title: title,
                fileName: finalFileName,
                fileSizeBytes: Int64(zipData.count)
            )
            context.insert(record)
            try? context.save()
        }

        return EPUBExportResult(
            fileURL: outputURL,
            chapterCount: input.items.count + 1,
            fileSizeBytes: Int64(zipData.count)
        )
    }

    private static func labelForKind(_ kind: CollectionItemKind, labels: PaginationLabels) -> String {
        switch kind {
        case .preface: return labels.preface
        case .dedication: return labels.dedication
        case .afterword: return labels.afterword
        default: return labels.untitled
        }
    }

    private static func makeCSS(style: TypesettingStyle) -> String {
        let align: String
        switch style.alignment {
        case .leading: align = "left"
        case .center: align = "center"
        case .trailing: align = "right"
        }
        return """
        body {
          font-family: "Songti SC", "Noto Serif CJK SC", Georgia, serif;
          background-color: \(style.paperColorHex);
          color: \(style.textColorHex);
          margin: 2em 1.6em;
          line-height: 1.85;
          text-align: \(align);
        }
        h1.chapter { font-size: 1.5em; text-align: center; margin: 35% 0 1em; font-weight: 500; }
        h2.poem-title, h2.section-title { font-size: 1.25em; font-weight: 500; margin-bottom: 1em; }
        p.epigraph { font-style: italic; opacity: 0.72; font-size: 0.9em; margin-bottom: 1.2em; }
        .verse, .prose { white-space: pre-wrap; font-size: 1em; }
        .meta, .caption { font-size: 0.85em; opacity: 0.65; margin-top: 1.5em; }
        .cover-wrap { text-align: center; margin-top: 20%; }
        .cover-img { max-width: 100%; height: auto; }
        .image-wrap { text-align: center; margin: 1.5em 0; }
        .image-wrap img { max-width: 100%; height: auto; }
        """
    }

    private static func makeCoverXHTML(title: String, subtitle: String, author: String, hasCoverImage: Bool) -> String {
        let inner: String
        if hasCoverImage {
            inner = "<div class=\"cover-wrap\"><img class=\"cover-img\" src=\"images/cover.png\" alt=\"\(escapeHTML(title))\"/></div>"
        } else {
            inner = "<div class=\"cover-wrap\"><h1>\(escapeHTML(title))</h1><p>\(escapeHTML(subtitle))</p><p>\(escapeHTML(author))</p></div>"
        }
        return makeSimpleXHTML(title: title, bodyHTML: inner)
    }

    private static func makeSimpleXHTML(title: String, bodyHTML: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE html>
        <html xmlns="http://www.w3.org/1999/xhtml" xml:lang="zh-Hans">
        <head>
          <meta charset="UTF-8"/>
          <title>\(escapeHTML(title))</title>
          <link rel="stylesheet" type="text/css" href="styles.css"/>
        </head>
        <body>
          \(bodyHTML)
        </body>
        </html>
        """
    }

    private static func makeNavXHTML(tocTitle: String, links: [(href: String, label: String, indent: Int)]) -> String {
        let items = links.map { link in
            let prefix = link.indent > 0 ? "&#160;&#160;" : ""
            return "<li><a href=\"\(link.href)\">\(prefix)\(escapeHTML(link.label))</a></li>"
        }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE html>
        <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="zh-Hans">
        <head><meta charset="UTF-8"/><title>\(escapeHTML(tocTitle))</title></head>
        <body>
          <nav epub:type="toc" id="toc">
            <h1>\(escapeHTML(tocTitle))</h1>
            <ol>\(items)</ol>
          </nav>
        </body>
        </html>
        """
    }

    private static func makeContentOPF(
        bookID: String,
        title: String,
        author: String,
        manifestItems: [String],
        spineItems: [String]
    ) -> String {
        let modified = ISO8601DateFormatter().string(from: Date())
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="pub-id">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:identifier id="pub-id">\(bookID)</dc:identifier>
            <dc:title>\(escapeHTML(title))</dc:title>
            <dc:creator>\(escapeHTML(author))</dc:creator>
            <dc:language>zh-Hans</dc:language>
            <meta property="dcterms:modified">\(modified)</meta>
          </metadata>
          <manifest>
            \(manifestItems.joined(separator: "\n    "))
          </manifest>
          <spine>
            \(spineItems.joined(separator: "\n    "))
          </spine>
        </package>
        """
    }

    private static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

// MARK: - Minimal Pure-Swift EPUB-Compliant ZIP Builder (STORE Method)

private enum SimpleZipBuilder {
    static func buildArchive(entries: [(path: String, data: Data)]) -> Data {
        var archive = Data()
        var centralDirectory = Data()

        for (path, data) in entries {
            let nameData = Data(path.utf8)
            let crc = crc32(data)
            let localHeaderOffset = UInt32(archive.count)
            let size = UInt32(data.count)

            // Local file header (30 bytes + filename)
            archive.appendUInt32(0x04034B50)
            archive.appendUInt16(20) // version needed
            archive.appendUInt16(0x0800) // UTF-8 flag
            archive.appendUInt16(0) // STORE
            archive.appendUInt16(0) // mod time
            archive.appendUInt16(0) // mod date
            archive.appendUInt32(crc)
            archive.appendUInt32(size)
            archive.appendUInt32(size)
            archive.appendUInt16(UInt16(nameData.count))
            archive.appendUInt16(0) // extra len
            archive.append(nameData)
            archive.append(data)

            // Central directory header (46 bytes + filename)
            centralDirectory.appendUInt32(0x02014B50)
            centralDirectory.appendUInt16(20)
            centralDirectory.appendUInt16(20)
            centralDirectory.appendUInt16(0x0800)
            centralDirectory.appendUInt16(0) // STORE
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt32(crc)
            centralDirectory.appendUInt32(size)
            centralDirectory.appendUInt32(size)
            centralDirectory.appendUInt16(UInt16(nameData.count))
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt32(0)
            centralDirectory.appendUInt32(localHeaderOffset)
            centralDirectory.append(nameData)
        }

        let cdOffset = UInt32(archive.count)
        let cdSize = UInt32(centralDirectory.count)
        archive.append(centralDirectory)

        // End of central directory (22 bytes)
        archive.appendUInt32(0x06054B50)
        archive.appendUInt16(0)
        archive.appendUInt16(0)
        archive.appendUInt16(UInt16(entries.count))
        archive.appendUInt16(UInt16(entries.count))
        archive.appendUInt32(cdSize)
        archive.appendUInt32(cdOffset)
        archive.appendUInt16(0)

        return archive
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                let mask = (crc & 1) == 1 ? UInt32(0xEDB88320) : 0
                crc = (crc >> 1) ^ mask
            }
        }
        return ~crc
    }
}

private extension Data {
    mutating func appendUInt16(_ value: UInt16) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }

    mutating func appendUInt32(_ value: UInt32) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}
