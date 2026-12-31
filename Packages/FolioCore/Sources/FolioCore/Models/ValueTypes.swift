import Foundation

/// Supported font styles for poetry writing, book covers, and interior typesetting.
public enum FolioFontStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case songti
    case heiti
    case kaiti
    case systemSerif
    case systemSans

    public var id: String { rawValue }

    public var localizationKey: String {
        "font_style.\(rawValue)"
    }
}

/// Text alignment options for covers and interior poetry pages.
public enum FolioTextAlignment: String, Codable, CaseIterable, Identifiable, Sendable {
    case leading
    case center
    case trailing

    public var id: String { rawValue }
}

/// Supported app interface languages.
public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case zhHans = "zh-Hans"
    case en

    public var id: String { rawValue }
}

/// Supported app appearance modes.
public enum AppAppearance: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }
}

/// Six built-in literary cover templates for V1.0.
public enum CoverTemplate: String, Codable, CaseIterable, Identifiable, Sendable {
    case minimalPaper
    case classicCloth
    case modernTypography
    case monochromePhoto
    case traditionalLiterary
    case solidBinding

    public var id: String { rawValue }
}

/// Vertical placement of title block on a book cover.
public enum CoverTextPosition: String, Codable, CaseIterable, Identifiable, Sendable {
    case top
    case center
    case bottom

    public var id: String { rawValue }
}

/// Vertical placement of a poem on an interior page.
public enum PoemVerticalPosition: String, Codable, CaseIterable, Identifiable, Sendable {
    case top
    case upperThird
    case center

    public var id: String { rawValue }
}

/// Placement of page numbers on interior pages.
public enum PageNumberPosition: String, Codable, CaseIterable, Identifiable, Sendable {
    case bottomCenter
    case bottomTrailing
    case topTrailing

    public var id: String { rawValue }
}

/// Display format for interior page numbers.
public enum PageNumberStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case arabic      // 1, 2, 3
    case padded      // 01, 02, 03
    case roman       // I, II, III

    public var id: String { rawValue }

    public func format(_ number: Int) -> String {
        switch self {
        case .arabic: return "\(number)"
        case .padded: return String(format: "%02d", number)
        case .roman: return Self.toRoman(number)
        }
    }

    private static func toRoman(_ number: Int) -> String {
        guard number > 0 && number < 4000 else { return "\(number)" }
        let table: [(Int, String)] = [
            (1000, "M"), (900, "CM"), (500, "D"), (400, "CD"),
            (100, "C"), (90, "XC"), (50, "L"), (40, "XL"),
            (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")
        ]
        var n = number
        var out = ""
        for (value, symbol) in table {
            while n >= value {
                out += symbol
                n -= value
            }
        }
        return out
    }
}

/// Physical book trim size specification, independent of device screen dimensions.
public enum BookTrimSize: Codable, Equatable, Hashable, Sendable {
    case a5
    case a4
    case b6
    case square
    case custom(width: Double, height: Double)

    public var pointSize: CGSize {
        switch self {
        case .a5: return CGSize(width: 420, height: 595)
        case .a4: return CGSize(width: 595, height: 842)
        case .b6: return CGSize(width: 354, height: 499)
        case .square: return CGSize(width: 480, height: 480)
        case .custom(let w, let h): return CGSize(width: max(260, w), height: max(260, h))
        }
    }

    public var aspectRatio: Double {
        let s = pointSize
        return s.width / max(1, s.height)
    }

    public var presetKey: String {
        switch self {
        case .a5: return "a5"
        case .a4: return "a4"
        case .b6: return "b6"
        case .square: return "square"
        case .custom: return "custom"
        }
    }
}

/// Reusable saved binding/typesetting preset that can be applied across collections.
public struct DesignPreset: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var coverStyle: CoverStyle
    public var typesettingStyle: TypesettingStyle
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        coverStyle: CoverStyle,
        typesettingStyle: TypesettingStyle,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.coverStyle = coverStyle
        self.typesettingStyle = typesettingStyle
        self.createdAt = createdAt
    }
}

/// Bookshelf ownership category.
public enum CollectionOwnership: String, Codable, CaseIterable, Identifiable, Sendable {
    case mine
    case gifted

    public var id: String { rawValue }
}

/// Node types inside a poetry collection.
public enum CollectionItemKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case titlePage
    case preface
    case chapter
    case poem
    case dedication
    case imageInsert
    case blankPage
    case afterword

    public var id: String { rawValue }
}

/// Export record categories.
public enum ExportKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case pdfCollection
    case epubCollection
    case poemImage
    case giftPDF
    case backupJSON

    public var id: String { rawValue }
}

/// Value-type configuration for a collection's book cover.
public struct CoverStyle: Codable, Equatable, Sendable {
    public var template: CoverTemplate
    public var backgroundColorHex: String
    public var accentColorHex: String
    public var textColorHex: String
    public var imageData: Data?
    public var imageCropScale: Double
    public var imageCropOffsetX: Double
    public var imageCropOffsetY: Double
    public var fontStyle: FolioFontStyle
    public var titleFontSize: Double
    public var subtitleFontSize: Double
    public var authorFontSize: Double
    public var letterSpacing: Double
    public var textAlignment: FolioTextAlignment
    public var verticalPosition: CoverTextPosition
    public var backCoverNote: String

    public init(
        template: CoverTemplate = .minimalPaper,
        backgroundColorHex: String = "#F6F1E6",
        accentColorHex: String = "#7A5C43",
        textColorHex: String = "#1E1D1A",
        imageData: Data? = nil,
        imageCropScale: Double = 1.0,
        imageCropOffsetX: Double = 0.0,
        imageCropOffsetY: Double = 0.0,
        fontStyle: FolioFontStyle = .songti,
        titleFontSize: Double = 26,
        subtitleFontSize: Double = 14,
        authorFontSize: Double = 13,
        letterSpacing: Double = 1.0,
        textAlignment: FolioTextAlignment = .center,
        verticalPosition: CoverTextPosition = .center,
        backCoverNote: String = ""
    ) {
        self.template = template
        self.backgroundColorHex = backgroundColorHex
        self.accentColorHex = accentColorHex
        self.textColorHex = textColorHex
        self.imageData = imageData
        self.imageCropScale = imageCropScale
        self.imageCropOffsetX = imageCropOffsetX
        self.imageCropOffsetY = imageCropOffsetY
        self.fontStyle = fontStyle
        self.titleFontSize = titleFontSize
        self.subtitleFontSize = subtitleFontSize
        self.authorFontSize = authorFontSize
        self.letterSpacing = letterSpacing
        self.textAlignment = textAlignment
        self.verticalPosition = verticalPosition
        self.backCoverNote = backCoverNote
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        template = try c.decodeIfPresent(CoverTemplate.self, forKey: .template) ?? .minimalPaper
        backgroundColorHex = try c.decodeIfPresent(String.self, forKey: .backgroundColorHex) ?? "#F6F1E6"
        accentColorHex = try c.decodeIfPresent(String.self, forKey: .accentColorHex) ?? "#7A5C43"
        textColorHex = try c.decodeIfPresent(String.self, forKey: .textColorHex) ?? "#1E1D1A"
        imageData = try c.decodeIfPresent(Data.self, forKey: .imageData)
        imageCropScale = try c.decodeIfPresent(Double.self, forKey: .imageCropScale) ?? 1.0
        imageCropOffsetX = try c.decodeIfPresent(Double.self, forKey: .imageCropOffsetX) ?? 0.0
        imageCropOffsetY = try c.decodeIfPresent(Double.self, forKey: .imageCropOffsetY) ?? 0.0
        fontStyle = try c.decodeIfPresent(FolioFontStyle.self, forKey: .fontStyle) ?? .songti
        titleFontSize = try c.decodeIfPresent(Double.self, forKey: .titleFontSize) ?? 26
        subtitleFontSize = try c.decodeIfPresent(Double.self, forKey: .subtitleFontSize) ?? 14
        authorFontSize = try c.decodeIfPresent(Double.self, forKey: .authorFontSize) ?? 13
        letterSpacing = try c.decodeIfPresent(Double.self, forKey: .letterSpacing) ?? 1.0
        textAlignment = try c.decodeIfPresent(FolioTextAlignment.self, forKey: .textAlignment) ?? .center
        verticalPosition = try c.decodeIfPresent(CoverTextPosition.self, forKey: .verticalPosition) ?? .center
        backCoverNote = try c.decodeIfPresent(String.self, forKey: .backCoverNote) ?? ""
    }

    public static let `default` = CoverStyle()

    /// Curated default palette for each template.
    public static func preset(for template: CoverTemplate) -> CoverStyle {
        switch template {
        case .minimalPaper:
            return CoverStyle(template: .minimalPaper, backgroundColorHex: "#F6F1E6", accentColorHex: "#7A5C43", textColorHex: "#1E1D1A", fontStyle: .songti, textAlignment: .center, verticalPosition: .center)
        case .classicCloth:
            return CoverStyle(template: .classicCloth, backgroundColorHex: "#2C3531", accentColorHex: "#C9B38C", textColorHex: "#F2EDE2", fontStyle: .songti, textAlignment: .center, verticalPosition: .center)
        case .modernTypography:
            return CoverStyle(template: .modernTypography, backgroundColorHex: "#FAF8F4", accentColorHex: "#8C3B2B", textColorHex: "#161614", fontStyle: .heiti, titleFontSize: 28, letterSpacing: 2.0, textAlignment: .leading, verticalPosition: .top)
        case .monochromePhoto:
            return CoverStyle(template: .monochromePhoto, backgroundColorHex: "#1C1C1A", accentColorHex: "#D8D4CC", textColorHex: "#FAF8F4", fontStyle: .songti, textAlignment: .leading, verticalPosition: .bottom)
        case .traditionalLiterary:
            return CoverStyle(template: .traditionalLiterary, backgroundColorHex: "#EFE9DC", accentColorHex: "#8E352E", textColorHex: "#221E1B", fontStyle: .kaiti, titleFontSize: 28, letterSpacing: 2.5, textAlignment: .center, verticalPosition: .top)
        case .solidBinding:
            return CoverStyle(template: .solidBinding, backgroundColorHex: "#465461", accentColorHex: "#2B343D", textColorHex: "#F4F1EA", fontStyle: .systemSerif, textAlignment: .leading, verticalPosition: .center)
        }
    }
}

/// Value-type configuration for interior poetry typesetting.
public struct TypesettingStyle: Codable, Equatable, Sendable {
    public var bookTrimSize: BookTrimSize
    public var fontStyle: FolioFontStyle
    public var englishFontStyle: FolioFontStyle
    public var fontSize: Double
    public var lineSpacing: Double
    public var paragraphSpacing: Double
    public var letterSpacing: Double
    public var topMargin: Double
    public var bottomMargin: Double
    public var leadingMargin: Double
    public var trailingMargin: Double
    public var alignment: FolioTextAlignment
    public var paperColorHex: String
    public var textColorHex: String
    public var titleFontSize: Double
    public var titleSpacing: Double
    public var showPageNumbers: Bool
    public var pageNumberPosition: PageNumberPosition
    public var pageNumberStyle: PageNumberStyle
    public var poemStartsOnNewPage: Bool
    public var verticalPosition: PoemVerticalPosition
    public var showThemePrompt: Bool

    public init(
        bookTrimSize: BookTrimSize = .a5,
        fontStyle: FolioFontStyle = .songti,
        englishFontStyle: FolioFontStyle = .systemSerif,
        fontSize: Double = 17,
        lineSpacing: Double = 9,
        paragraphSpacing: Double = 14,
        letterSpacing: Double = 0.5,
        topMargin: Double = 48,
        bottomMargin: Double = 48,
        leadingMargin: Double = 32,
        trailingMargin: Double = 32,
        alignment: FolioTextAlignment = .leading,
        paperColorHex: String = "#FAF8F4",
        textColorHex: String = "#1E1D1A",
        titleFontSize: Double = 22,
        titleSpacing: Double = 20,
        showPageNumbers: Bool = true,
        pageNumberPosition: PageNumberPosition = .bottomCenter,
        pageNumberStyle: PageNumberStyle = .arabic,
        poemStartsOnNewPage: Bool = true,
        verticalPosition: PoemVerticalPosition = .upperThird,
        showThemePrompt: Bool = false
    ) {
        self.bookTrimSize = bookTrimSize
        self.fontStyle = fontStyle
        self.englishFontStyle = englishFontStyle
        self.fontSize = fontSize
        self.lineSpacing = lineSpacing
        self.paragraphSpacing = paragraphSpacing
        self.letterSpacing = letterSpacing
        self.topMargin = topMargin
        self.bottomMargin = bottomMargin
        self.leadingMargin = leadingMargin
        self.trailingMargin = trailingMargin
        self.alignment = alignment
        self.paperColorHex = paperColorHex
        self.textColorHex = textColorHex
        self.titleFontSize = titleFontSize
        self.titleSpacing = titleSpacing
        self.showPageNumbers = showPageNumbers
        self.pageNumberPosition = pageNumberPosition
        self.pageNumberStyle = pageNumberStyle
        self.poemStartsOnNewPage = poemStartsOnNewPage
        self.verticalPosition = verticalPosition
        self.showThemePrompt = showThemePrompt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bookTrimSize = try c.decodeIfPresent(BookTrimSize.self, forKey: .bookTrimSize) ?? .a5
        fontStyle = try c.decodeIfPresent(FolioFontStyle.self, forKey: .fontStyle) ?? .songti
        englishFontStyle = try c.decodeIfPresent(FolioFontStyle.self, forKey: .englishFontStyle) ?? .systemSerif
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 17
        lineSpacing = try c.decodeIfPresent(Double.self, forKey: .lineSpacing) ?? 9
        paragraphSpacing = try c.decodeIfPresent(Double.self, forKey: .paragraphSpacing) ?? 14
        letterSpacing = try c.decodeIfPresent(Double.self, forKey: .letterSpacing) ?? 0.5
        topMargin = try c.decodeIfPresent(Double.self, forKey: .topMargin) ?? 48
        bottomMargin = try c.decodeIfPresent(Double.self, forKey: .bottomMargin) ?? 48
        leadingMargin = try c.decodeIfPresent(Double.self, forKey: .leadingMargin) ?? 32
        trailingMargin = try c.decodeIfPresent(Double.self, forKey: .trailingMargin) ?? 32
        alignment = try c.decodeIfPresent(FolioTextAlignment.self, forKey: .alignment) ?? .leading
        paperColorHex = try c.decodeIfPresent(String.self, forKey: .paperColorHex) ?? "#FAF8F4"
        textColorHex = try c.decodeIfPresent(String.self, forKey: .textColorHex) ?? "#1E1D1A"
        titleFontSize = try c.decodeIfPresent(Double.self, forKey: .titleFontSize) ?? 22
        titleSpacing = try c.decodeIfPresent(Double.self, forKey: .titleSpacing) ?? 20
        showPageNumbers = try c.decodeIfPresent(Bool.self, forKey: .showPageNumbers) ?? true
        pageNumberPosition = try c.decodeIfPresent(PageNumberPosition.self, forKey: .pageNumberPosition) ?? .bottomCenter
        pageNumberStyle = try c.decodeIfPresent(PageNumberStyle.self, forKey: .pageNumberStyle) ?? .arabic
        poemStartsOnNewPage = try c.decodeIfPresent(Bool.self, forKey: .poemStartsOnNewPage) ?? true
        verticalPosition = try c.decodeIfPresent(PoemVerticalPosition.self, forKey: .verticalPosition) ?? .upperThird
        showThemePrompt = try c.decodeIfPresent(Bool.self, forKey: .showThemePrompt) ?? false
    }

    public static let `default` = TypesettingStyle()
}

/// Reader-only viewing preferences, kept strictly separate from the author's publishing TypesettingStyle.
public struct ReaderPreferences: Codable, Equatable, Sendable {
    public var darkReadingMode: Bool
    public var fontScale: Double

    public init(darkReadingMode: Bool = false, fontScale: Double = 1.0) {
        self.darkReadingMode = darkReadingMode
        self.fontScale = fontScale
    }

    public static let `default` = ReaderPreferences()
}

/// Immutable snapshot of a single item captured when finalizing an Edition.
public struct EditionItemSnapshot: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var orderIndex: Int
    public var kind: CollectionItemKind
    public var title: String
    public var textContent: String
    public var epigraph: String
    public var location: String
    public var writtenAt: Date?
    public var imageData: Data?
    public var typesettingOverride: TypesettingStyle?
    public var themeID: String?
    public var themeText: String?
    public var themeCategory: String?
    public var themeSelectedAt: Date?

    public init(
        id: UUID = UUID(),
        orderIndex: Int,
        kind: CollectionItemKind,
        title: String = "",
        textContent: String = "",
        epigraph: String = "",
        location: String = "",
        writtenAt: Date? = nil,
        imageData: Data? = nil,
        typesettingOverride: TypesettingStyle? = nil,
        themeID: String? = nil,
        themeText: String? = nil,
        themeCategory: String? = nil,
        themeSelectedAt: Date? = nil
    ) {
        self.id = id
        self.orderIndex = orderIndex
        self.kind = kind
        self.title = title
        self.textContent = textContent
        self.epigraph = epigraph
        self.location = location
        self.writtenAt = writtenAt
        self.imageData = imageData
        self.typesettingOverride = typesettingOverride
        self.themeID = themeID
        self.themeText = themeText
        self.themeCategory = themeCategory
        self.themeSelectedAt = themeSelectedAt
    }
}
