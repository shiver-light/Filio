import Foundation

// MARK: - Modes, Options & Models

public enum TitleBracketStyle: String, CaseIterable, Identifiable, Hashable, Sendable {
    case doubleAngle         // 《》
    case singleAngle         // 〈〉
    case doubleCorner        // 『』
    case singleCorner        // 「」
    case verticalDoubleAngle // ︽︾
    case verticalSingleAngle // ︿﹀
    case verticalDoubleCorner // ﹃﹄
    case verticalSingleCorner // ﹁﹂
    case lenticular          // 【】

    public var id: String { rawValue }

    public var openMark: Character {
        switch self {
        case .doubleAngle: return "《"
        case .singleAngle: return "〈"
        case .doubleCorner: return "『"
        case .singleCorner: return "「"
        case .verticalDoubleAngle: return "︽"
        case .verticalSingleAngle: return "︿"
        case .verticalDoubleCorner: return "﹃"
        case .verticalSingleCorner: return "﹁"
        case .lenticular: return "【"
        }
    }

    public var closeMark: Character {
        switch self {
        case .doubleAngle: return "》"
        case .singleAngle: return "〉"
        case .doubleCorner: return "』"
        case .singleCorner: return "」"
        case .verticalDoubleAngle: return "︾"
        case .verticalSingleAngle: return "﹀"
        case .verticalDoubleCorner: return "﹄"
        case .verticalSingleCorner: return "﹂"
        case .lenticular: return "】"
        }
    }

    public var displayLabel: String {
        "\(openMark)\(closeMark)"
    }

    public var isCornerQuote: Bool {
        switch self {
        case .doubleCorner, .singleCorner, .verticalDoubleCorner, .verticalSingleCorner:
            return true
        default:
            return false
        }
    }
}

public enum PoemImportMode: String, CaseIterable, Identifiable, Sendable {
    case auto
    case bookTitleMarks
    case markdownHeadings
    case customDelimiter
    case manualSplit

    public var id: String { rawValue }
}

public enum PoemImportFileFormat: String, Sendable {
    case txt
    case markdown
    case docx
    case unknown

    public static func detect(from url: URL) -> PoemImportFileFormat {
        switch url.pathExtension.lowercased() {
        case "txt", "text": return .txt
        case "md", "markdown": return .markdown
        case "docx": return .docx
        default: return .unknown
        }
    }
}

public enum PoemImportError: LocalizedError, Equatable, Sendable {
    case emptyInput
    case unsupportedEncoding
    case docxReserved
    case unsupportedFileType(String)
    case noSelectedPoems

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "The imported text is empty."
        case .unsupportedEncoding:
            return "Unable to decode text encoding (expected UTF-8 or UTF-16)."
        case .docxReserved:
            return "DOCX import is reserved for a future update. Please import TXT or Markdown files."
        case .unsupportedFileType(let ext):
            return "Unsupported file format: .\(ext)"
        case .noSelectedPoems:
            return "No poems selected for import."
        }
    }
}

public struct PoemImportOptions: Equatable, Sendable {
    public var mode: PoemImportMode
    public var enabledBracketStyles: Set<TitleBracketStyle>
    public var customSeparator: String
    public var customTitleMarker: String
    public var treatFirstLineAsTitleWithSeparator: Bool

    public init(
        mode: PoemImportMode = .auto,
        enabledBracketStyles: Set<TitleBracketStyle> = Set(TitleBracketStyle.allCases),
        customSeparator: String = "---",
        customTitleMarker: String = "",
        treatFirstLineAsTitleWithSeparator: Bool = false
    ) {
        self.mode = mode
        self.enabledBracketStyles = enabledBracketStyles
        self.customSeparator = customSeparator
        self.customTitleMarker = customTitleMarker
        self.treatFirstLineAsTitleWithSeparator = treatFirstLineAsTitleWithSeparator
    }
}

public struct ImportedPoemCandidate: Identifiable, Equatable, Sendable {
    public var id: UUID
    public var orderIndex: Int
    public var title: String
    public var body: String
    public var epigraph: String
    public var writtenAt: Date?
    public var isSelected: Bool
    public var isDuplicate: Bool
    public var isUnassignedLeadingText: Bool
    public var rawTitleLine: String?

    public init(
        id: UUID = UUID(),
        orderIndex: Int,
        title: String,
        body: String,
        epigraph: String = "",
        writtenAt: Date? = nil,
        isSelected: Bool = true,
        isDuplicate: Bool = false,
        isUnassignedLeadingText: Bool = false,
        rawTitleLine: String? = nil
    ) {
        self.id = id
        self.orderIndex = orderIndex
        self.title = title
        self.body = body
        self.epigraph = epigraph
        self.writtenAt = writtenAt
        self.isSelected = isSelected
        self.isDuplicate = isDuplicate
        self.isUnassignedLeadingText = isUnassignedLeadingText
        self.rawTitleLine = rawTitleLine
    }

    public var wordCount: Int {
        body.filter { !$0.isNewline }.count
    }

    public func excerpt(maxLines: Int = 2) -> String {
        guard !body.isEmpty else { return "" }
        let lines = body.components(separatedBy: "\n")
        let nonEmpty = lines.drop(while: { $0.trimmingCharacters(in: .whitespaces).isEmpty })
        let slice = Array((nonEmpty.isEmpty ? lines[...] : nonEmpty).prefix(maxLines))
        return slice.joined(separator: "\n")
    }
}

public struct PoemImportParseResult: Equatable, Sendable {
    public var candidates: [ImportedPoemCandidate]
    public var hasAmbiguity: Bool
    public var ambiguityReason: String?

    public init(candidates: [ImportedPoemCandidate], hasAmbiguity: Bool = false, ambiguityReason: String? = nil) {
        self.candidates = candidates
        self.hasAmbiguity = hasAmbiguity
        self.ambiguityReason = ambiguityReason
    }
}

// MARK: - Deterministic Parser

/// Deterministic rule-based parser for splitting pasted text, TXT, or Markdown into poetry candidates.
/// Preserves all internal newlines, blank lines, indentation, punctuation, and Traditional/Simplified script.
public enum PoemImportParser {

    /// Decodes UTF-8 / UTF-16 (with or without BOM) and normalizes CRLF/CR line endings to LF.
    public static func decodeText(from data: Data) throws -> String {
        guard !data.isEmpty else {
            throw PoemImportError.emptyInput
        }

        var decoded: String?
        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            decoded = String(data: data.dropFirst(3), encoding: .utf8)
        } else if data.starts(with: [0xFF, 0xFE]) {
            decoded = String(data: data.dropFirst(2), encoding: .utf16LittleEndian)
        } else if data.starts(with: [0xFE, 0xFF]) {
            decoded = String(data: data.dropFirst(2), encoding: .utf16BigEndian)
        } else if let utf8 = String(data: data, encoding: .utf8) {
            decoded = utf8
        } else if let utf16LE = String(data: data, encoding: .utf16LittleEndian) {
            decoded = utf16LE
        } else if let utf16BE = String(data: data, encoding: .utf16BigEndian) {
            decoded = utf16BE
        }

        guard let raw = decoded else {
            throw PoemImportError.unsupportedEncoding
        }

        return normalizeLineEndings(raw)
    }

    public static func normalizeLineEndings(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    /// Parses raw text into ordered `ImportedPoemCandidate` items without modifying original poem wording.
    public static func parse(_ rawText: String, options: PoemImportOptions = PoemImportOptions()) -> PoemImportParseResult {
        let normalized = normalizeLineEndings(rawText)
        guard !normalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return PoemImportParseResult(candidates: [])
        }

        let lines = normalized.components(separatedBy: "\n")

        if options.mode == .manualSplit {
            return PoemImportParseResult(
                candidates: [
                    ImportedPoemCandidate(
                        orderIndex: 0,
                        title: "",
                        body: normalized,
                        isUnassignedLeadingText: true
                    )
                ]
            )
        }

        var candidates: [ImportedPoemCandidate] = []
        var currentTitle: String?
        var currentRawTitleLine: String?
        var currentBodyLines: [String] = []
        var matchedStyles: Set<TitleBracketStyle> = []
        var sawBookMarkTitle = false
        var sawMarkdownTitle = false
        var sawSeparator = false
        var sawUnassignedLeading = false

        func flushCurrent(isUnassigned: Bool = false) {
            let body = trimBoundarySingleNewlines(currentBodyLines)
            if currentTitle != nil || !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                candidates.append(
                    ImportedPoemCandidate(
                        orderIndex: candidates.count,
                        title: currentTitle ?? "",
                        body: body,
                        isUnassignedLeadingText: isUnassigned,
                        rawTitleLine: currentRawTitleLine
                    )
                )
            }
            currentTitle = nil
            currentRawTitleLine = nil
            currentBodyLines = []
        }

        for line in lines {
            if let matchedTitle = matchTitle(line: line, options: options) {
                switch matchedTitle.kind {
                case .bookMark(let style):
                    sawBookMarkTitle = true
                    matchedStyles.insert(style)
                case .markdown:
                    sawMarkdownTitle = true
                case .custom:
                    break
                }

                if currentTitle != nil {
                    flushCurrent(isUnassigned: false)
                } else if !currentBodyLines.isEmpty {
                    let leadingBody = trimBoundarySingleNewlines(currentBodyLines)
                    if !leadingBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        sawUnassignedLeading = true
                        candidates.append(
                            ImportedPoemCandidate(
                                orderIndex: candidates.count,
                                title: "",
                                body: leadingBody,
                                isUnassignedLeadingText: true
                            )
                        )
                    }
                    currentBodyLines = []
                }
                currentTitle = matchedTitle.title
                currentRawTitleLine = line
                continue
            }

            if isSeparatorLine(line: line, options: options) {
                sawSeparator = true
                if currentTitle != nil || !currentBodyLines.isEmpty {
                    if currentTitle == nil && options.treatFirstLineAsTitleWithSeparator {
                        let nonEmptyIdx = currentBodyLines.firstIndex { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                        if let idx = nonEmptyIdx {
                            currentTitle = currentBodyLines[idx].trimmingCharacters(in: .whitespaces)
                            currentBodyLines.remove(at: idx)
                        }
                    }
                    flushCurrent(isUnassigned: currentTitle == nil)
                }
                continue
            }

            currentBodyLines.append(line)
        }

        if currentTitle != nil || !currentBodyLines.isEmpty {
            if currentTitle == nil && options.treatFirstLineAsTitleWithSeparator && sawSeparator {
                let nonEmptyIdx = currentBodyLines.firstIndex { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                if let idx = nonEmptyIdx {
                    currentTitle = currentBodyLines[idx].trimmingCharacters(in: .whitespaces)
                    currentBodyLines.remove(at: idx)
                }
            }
            flushCurrent(isUnassigned: currentTitle == nil)
        }

        var hasAmbiguity = false
        var reasons: [String] = []
        if sawBookMarkTitle && sawMarkdownTitle && options.mode == .auto {
            hasAmbiguity = true
            reasons.append("mixed_formats")
        }
        if matchedStyles.count > 1 {
            hasAmbiguity = true
            reasons.append("mixed_title_marks")
        }
        if matchedStyles.contains(where: \.isCornerQuote) {
            hasAmbiguity = true
            reasons.append("corner_quotes_detected")
        }
        if sawUnassignedLeading {
            hasAmbiguity = true
            reasons.append("unassigned_leading_text")
        }

        return PoemImportParseResult(
            candidates: candidates,
            hasAmbiguity: hasAmbiguity,
            ambiguityReason: reasons.isEmpty ? nil : reasons.joined(separator: ",")
        )
    }

    /// Demotes a candidate's detected title back into the previous candidate's body
    /// (preserving the original title line text) when a standalone quote line was actually part of a poem.
    public static func demoteTitleToPreviousBody(at index: Int, in candidates: inout [ImportedPoemCandidate]) {
        guard index > 0, index < candidates.count else { return }
        let current = candidates[index]
        let restoredLine = current.rawTitleLine ?? current.title
        var previous = candidates[index - 1]
        var addition = restoredLine
        if !current.body.isEmpty {
            addition += "\n" + current.body
        }
        if previous.body.isEmpty {
            previous.body = addition
        } else {
            previous.body += "\n" + addition
        }
        candidates[index - 1] = previous
        candidates.remove(at: index)
        for i in candidates.indices {
            candidates[i].orderIndex = i
        }
    }

    // MARK: - Title & Separator Rules

    private enum MatchedTitleKind {
        case bookMark(TitleBracketStyle)
        case markdown
        case custom
    }

    private static func matchTitle(line: String, options: PoemImportOptions) -> (title: String, kind: MatchedTitleKind)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }

        // Custom title marker (e.g. "题：" or "Title:")
        let marker = options.customTitleMarker.trimmingCharacters(in: .whitespaces)
        if !marker.isEmpty && trimmed.hasPrefix(marker) {
            let title = String(trimmed.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
            return (title, .custom)
        }

        switch options.mode {
        case .auto:
            if let (t, style) = extractBookTitleMark(trimmed, enabledStyles: options.enabledBracketStyles) {
                return (t, .bookMark(style))
            }
            if let t = extractMarkdownHeading(trimmed) {
                return (t, .markdown)
            }
            return nil
        case .bookTitleMarks:
            if let (t, style) = extractBookTitleMark(trimmed, enabledStyles: options.enabledBracketStyles) {
                return (t, .bookMark(style))
            }
            return nil
        case .markdownHeadings:
            if let t = extractMarkdownHeading(trimmed) {
                return (t, .markdown)
            }
            return nil
        case .customDelimiter, .manualSplit:
            return nil
        }
    }

    /// Matches ONLY standalone lines wrapped in one of the enabled paired marks:
    /// 《》, 〈〉, 『』, 「」, ︽︾, ︿﹀, ﹃﹄, ﹁﹂, 【】.
    /// Strips only the outermost pair while preserving internal punctuation and nested marks.
    private static func extractBookTitleMark(
        _ trimmedLine: String,
        enabledStyles: Set<TitleBracketStyle>
    ) -> (String, TitleBracketStyle)? {
        for style in TitleBracketStyle.allCases where enabledStyles.contains(style) {
            let open = style.openMark
            let close = style.closeMark
            guard trimmedLine.first == open, trimmedLine.last == close, trimmedLine.count >= 2 else {
                continue
            }
            // Verify that the opening mark at index 0 pairs with the closing mark at the very end
            // (so `《甲》与《乙》` on one line is NOT matched as a single title, while nested `《关于「冬夜」》` IS).
            var depth = 0
            var closedEarly = false
            let indices = trimmedLine.indices
            for idx in indices {
                let ch = trimmedLine[idx]
                if ch == open {
                    depth += 1
                } else if ch == close {
                    depth -= 1
                    if depth == 0 && idx != trimmedLine.index(before: trimmedLine.endIndex) {
                        closedEarly = true
                        break
                    }
                }
            }
            if !closedEarly && depth == 0 {
                let inner = String(trimmedLine.dropFirst().dropLast())
                return (inner, style)
            }
        }
        return nil
    }

    /// Matches Markdown H1 (`# Title`) or H2 (`## Title`) standalone lines.
    private static func extractMarkdownHeading(_ trimmedLine: String) -> String? {
        if trimmedLine.hasPrefix("## ") {
            return String(trimmedLine.dropFirst(3)).trimmingCharacters(in: .whitespaces)
        }
        if trimmedLine.hasPrefix("# ") {
            return String(trimmedLine.dropFirst(2)).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    private static func isSeparatorLine(line: String, options: PoemImportOptions) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }

        if options.mode == .customDelimiter {
            let sep = options.customSeparator.trimmingCharacters(in: .whitespaces)
            if !sep.isEmpty && trimmed == sep {
                return true
            }
            return false
        }

        if options.mode == .auto {
            return trimmed == "---" || trimmed == "***" || trimmed == "==="
        }
        return false
    }

    /// Removes at most one boundary newline immediately adjacent to a title/separator,
    /// while preserving all intentional blank lines and indentation inside the poem.
    private static func trimBoundarySingleNewlines(_ lines: [String]) -> String {
        var slice = ArraySlice(lines)
        if let first = slice.first, first.isEmpty {
            slice = slice.dropFirst()
        }
        if let last = slice.last, last.isEmpty {
            slice = slice.dropLast()
        }
        return slice.joined(separator: "\n")
    }
}
