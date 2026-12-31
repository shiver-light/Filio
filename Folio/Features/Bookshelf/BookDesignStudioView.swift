import SwiftUI
import SwiftData
import PhotosUI
import FolioCore
import DesignSystem

enum BookDesignCategory: String, CaseIterable, Identifiable {
    case cover
    case paper
    case font
    case layout
    case pageNumber

    var id: String { rawValue }
}

struct BookDesignStudioView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @Bindable var collection: Collection
    var initialCategory: BookDesignCategory = .cover

    @State private var category: BookDesignCategory = .cover
    @State private var coverStyle: CoverStyle = .default
    @State private var title: String = ""
    @State private var subtitle: String = ""
    @State private var authorName: String = ""
    @State private var selectedPhotoItem: PhotosPickerItem?

    @State private var selectedNodeID: UUID? // nil = global collection style
    @State private var typesetting: TypesettingStyle = .default
    @State private var customTrimW: Double = 420
    @State private var customTrimH: Double = 595

    @State private var presets: [DesignPreset] = []
    @State private var showSavePresetAlert = false
    @State private var newPresetName = ""
    @State private var hasLoaded = false

    private let coverSwatches: [(bg: String, accent: String, text: String)] = [
        ("#F6F1E6", "#7A5C43", "#1E1D1A"),
        ("#DED3B7", "#887756", "#3D3A2F"),
        ("#34483E", "#B9C4A4", "#EEE7D3"),
        ("#C9AC96", "#765D46", "#392E27"),
        ("#273444", "#B8A99A", "#F4F1EA"),
        ("#1C1C1A", "#A89F91", "#EAE6DF")
    ]

    private let paperPresets: [(name: String, paper: String, text: String)] = [
        ("宣白", "#FCFBF8", "#1E1D1A"),
        ("米黄", "#F8F6F1", "#292722"),
        ("青灰", "#EEF1EE", "#1E2220"),
        ("墨黑", "#171615", "#EAE6DF")
    ]

    private var trimPresetChoice: String {
        typesetting.bookTrimSize.presetKey
    }

    private var previewBookPage: BookPage {
        var input = PaginationBookInput(
            collection: collection,
            untitledLabel: settings.localized("manuscripts.untitled")
        )
        if selectedNodeID == nil {
            input = PaginationBookInput(
                title: title,
                subtitle: subtitle,
                authorName: authorName,
                summary: input.summary,
                coverStyle: coverStyle,
                typesettingStyle: typesetting,
                items: input.items
            )
        }
        let paginated = BookLayoutEngine.shared.layout(
            input: input,
            pageSize: typesetting.bookTrimSize.pointSize,
            labels: PaginationLabels(
                untitled: settings.localized("manuscripts.untitled"),
                preface: settings.localized("node.kind.preface"),
                dedication: settings.localized("node.kind.dedication"),
                afterword: settings.localized("node.kind.afterword"),
                tableOfContents: settings.localized("toc.title"),
                chapterFormat: settings.localized("toc.chapter_prefix")
            )
        )
        if let nodeID = selectedNodeID, let idx = paginated.pageIndex(for: nodeID) {
            return paginated.pages[idx]
        }
        return paginated.pages.first(where: {
            if case .poem = $0.kind { return true }
            return false
        }) ?? paginated.pages.first ?? BookPage(id: 0, pageNumber: 1, kind: .blankPage(style: typesetting))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                previewHeader
                FolioHairline()

                FolioSegmentedBar(
                    items: BookDesignCategory.allCases,
                    selection: $category
                ) { cat in
                    settings.localized("design.tab.\(cat.rawValue)")
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                FolioHairline()

                Form {
                    switch category {
                    case .cover:
                        coverControls
                    case .paper:
                        paperControls
                    case .font:
                        fontControls
                    case .layout:
                        layoutControls
                    case .pageNumber:
                        pageNumberControls
                    }
                }
            }
            .navigationTitle(settings.localized("design.studio.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            newPresetName = ""
                            showSavePresetAlert = true
                        } label: {
                            Label(settings.localized("design.preset.save"), systemImage: "bookmark")
                        }

                        if !presets.isEmpty {
                            Divider()
                            ForEach(presets) { preset in
                                Button(preset.name) {
                                    DesignPresetService.applyPreset(preset, to: collection, in: modelContext)
                                    loadFromCollection()
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "bookmark")
                    }
                    .accessibilityLabel(settings.localized("design.preset.menu"))

                    Button(settings.localized("editor.metadata.done")) {
                        persistAll()
                        dismiss()
                    }
                }
            }
            .alert(settings.localized("design.preset.save"), isPresented: $showSavePresetAlert) {
                TextField(settings.localized("design.preset.name_placeholder"), text: $newPresetName)
                Button(settings.localized("collection.metadata.save")) {
                    let trimmed = newPresetName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    DesignPresetService.savePreset(name: trimmed, coverStyle: coverStyle, typesettingStyle: typesetting)
                    presets = DesignPresetService.loadPresets()
                }
                Button(settings.localized("manuscripts.cancel"), role: .cancel) {}
            }
            .onAppear {
                category = initialCategory
                presets = DesignPresetService.loadPresets()
                loadFromCollection()
            }
            .onChange(of: coverStyle) { _, _ in if hasLoaded { persistAll() } }
            .onChange(of: typesetting) { _, _ in if hasLoaded { persistAll() } }
            .onChange(of: title) { _, _ in if hasLoaded { persistAll() } }
            .onChange(of: subtitle) { _, _ in if hasLoaded { persistAll() } }
            .onChange(of: authorName) { _, _ in if hasLoaded { persistAll() } }
        }
    }

    // MARK: - Live Preview Header

    private var previewHeader: some View {
        ZStack {
            FolioColors.surface(colorScheme)
            if category == .cover {
                BookCoverView(
                    title: title,
                    subtitle: subtitle,
                    authorName: authorName,
                    coverStyle: coverStyle,
                    untitledLabel: settings.localized("manuscripts.untitled")
                )
                .frame(height: 210)
                .padding(.vertical, 14)
            } else {
                let ratio = typesetting.bookTrimSize.aspectRatio
                let h: CGFloat = 230
                let w = min(300, h * ratio)
                BookPageView(
                    page: previewBookPage,
                    bookTitle: title,
                    bookSubtitle: subtitle,
                    bookAuthor: authorName,
                    coverStyle: coverStyle,
                    baseTypesetting: typesetting,
                    readerPreferences: .default,
                    untitledLabel: settings.localized("manuscripts.untitled"),
                    tocTitleLabel: settings.localized("toc.title"),
                    chapterFormat: settings.localized("toc.chapter_prefix")
                )
                .frame(width: w, height: h)
                .overlay(
                    Rectangle()
                        .strokeBorder(FolioColors.hairline(colorScheme), lineWidth: 0.75)
                )
                .padding(.vertical, 12)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Category 1: Cover

    @ViewBuilder
    private var coverControls: some View {
        Section(settings.localized("cover.section.template")) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(CoverTemplate.allCases) { template in
                        let isSelected = coverStyle.template == template
                        Button {
                            var preset = CoverStyle.preset(for: template)
                            preset.imageData = coverStyle.imageData
                            preset.imageCropScale = coverStyle.imageCropScale
                            preset.imageCropOffsetX = coverStyle.imageCropOffsetX
                            preset.imageCropOffsetY = coverStyle.imageCropOffsetY
                            preset.backCoverNote = coverStyle.backCoverNote
                            coverStyle = preset
                        } label: {
                            VStack(spacing: 6) {
                                BookCoverView(
                                    title: title.isEmpty ? "成册" : title,
                                    subtitle: "",
                                    authorName: "",
                                    coverStyle: CoverStyle.preset(for: template),
                                    untitledLabel: settings.localized("manuscripts.untitled")
                                )
                                .frame(width: 54)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 2)
                                        .strokeBorder(isSelected ? FolioColors.accent(colorScheme) : .clear, lineWidth: 2)
                                )
                                Text(settings.localized("cover.template.\(template.rawValue)"))
                                    .font(.caption2)
                                    .foregroundStyle(isSelected ? FolioColors.accent(colorScheme) : FolioColors.inkSecondary(colorScheme))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
        }

        Section(settings.localized("cover.section.text")) {
            TextField(settings.localized("collection.metadata.title"), text: $title)
            TextField(settings.localized("collection.metadata.subtitle"), text: $subtitle)
            TextField(settings.localized("collection.metadata.author"), text: $authorName)
            TextField(settings.localized("cover.back_note"), text: $coverStyle.backCoverNote)
        }

        Section(settings.localized("cover.section.colors")) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(coverSwatches, id: \.bg) { swatch in
                        Button {
                            coverStyle.backgroundColorHex = swatch.bg
                            coverStyle.accentColorHex = swatch.accent
                            coverStyle.textColorHex = swatch.text
                        } label: {
                            Circle()
                                .fill(Color(hex: swatch.bg))
                                .frame(width: 30, height: 30)
                                .overlay(
                                    Circle().strokeBorder(
                                        coverStyle.backgroundColorHex == swatch.bg ? FolioColors.accent(colorScheme) : FolioColors.hairline(colorScheme),
                                        lineWidth: coverStyle.backgroundColorHex == swatch.bg ? 2 : 0.75
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
        }

        Section(settings.localized("cover.section.image")) {
            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                Label(
                    settings.localized(coverStyle.imageData == nil ? "node.editor.select_image" : "node.editor.change_image"),
                    systemImage: "photo"
                )
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self) {
                        coverStyle.imageData = data
                        coverStyle.imageCropScale = 1.0
                        coverStyle.imageCropOffsetX = 0
                        coverStyle.imageCropOffsetY = 0
                    }
                }
            }

            if coverStyle.imageData != nil {
                Slider(value: $coverStyle.imageCropScale, in: 1.0...2.5, step: 0.05) {
                    Text(settings.localized("cover.image.zoom"))
                }
                Slider(value: $coverStyle.imageCropOffsetX, in: -80...80, step: 2) {
                    Text(settings.localized("cover.image.offset_x"))
                }
                Slider(value: $coverStyle.imageCropOffsetY, in: -80...80, step: 2) {
                    Text(settings.localized("cover.image.offset_y"))
                }
                Button(settings.localized("cover.image.remove"), role: .destructive) {
                    coverStyle.imageData = nil
                }
            }
        }

        Section(settings.localized("cover.section.typography")) {
            Picker(settings.localized("typesetting.font"), selection: $coverStyle.fontStyle) {
                ForEach(FolioFontStyle.allCases) { f in
                    Text(settings.localized(f.localizationKey)).tag(f)
                }
            }
            Picker(settings.localized("typesetting.alignment"), selection: $coverStyle.textAlignment) {
                ForEach(FolioTextAlignment.allCases) { a in
                    Text(settings.localized("alignment.\(a.rawValue)")).tag(a)
                }
            }
            .pickerStyle(.segmented)

            Picker(settings.localized("cover.vertical_position"), selection: $coverStyle.verticalPosition) {
                ForEach(CoverTextPosition.allCases) { p in
                    Text(settings.localized("cover.position.\(p.rawValue)")).tag(p)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    // MARK: - Category 2: Paper & Trim Size

    @ViewBuilder
    private var paperControls: some View {
        Section(settings.localized("design.section.trim_size")) {
            Picker(settings.localized("design.trim_size"), selection: Binding(
                get: { trimPresetChoice },
                set: { key in
                    switch key {
                    case "a5": typesetting.bookTrimSize = .a5
                    case "a4": typesetting.bookTrimSize = .a4
                    case "b6": typesetting.bookTrimSize = .b6
                    case "square": typesetting.bookTrimSize = .square
                    default: typesetting.bookTrimSize = .custom(width: customTrimW, height: customTrimH)
                    }
                }
            )) {
                Text("A5").tag("a5")
                Text("A4").tag("a4")
                Text("B6").tag("b6")
                Text(settings.localized("design.trim.square")).tag("square")
                Text(settings.localized("pdf.size.custom")).tag("custom")
            }

            if case .custom = typesetting.bookTrimSize {
                Stepper(settings.localizedFormat("pdf.custom_width", Int(customTrimW)), value: $customTrimW, in: 280...700, step: 20)
                    .onChange(of: customTrimW) { _, w in typesetting.bookTrimSize = .custom(width: w, height: customTrimH) }
                Stepper(settings.localizedFormat("pdf.custom_height", Int(customTrimH)), value: $customTrimH, in: 280...950, step: 20)
                    .onChange(of: customTrimH) { _, h in typesetting.bookTrimSize = .custom(width: customTrimW, height: h) }
            }
        }

        Section(settings.localized("typesetting.section.paper")) {
            HStack(spacing: 14) {
                ForEach(paperPresets, id: \.paper) { preset in
                    Button {
                        typesetting.paperColorHex = preset.paper
                        typesetting.textColorHex = preset.text
                    } label: {
                        VStack(spacing: 4) {
                            Circle()
                                .fill(Color(hex: preset.paper))
                                .frame(width: 28, height: 28)
                                .overlay(
                                    Circle().strokeBorder(
                                        typesetting.paperColorHex == preset.paper ? FolioColors.accent(colorScheme) : FolioColors.hairline(colorScheme),
                                        lineWidth: typesetting.paperColorHex == preset.paper ? 2 : 0.75
                                    )
                                )
                            Text(preset.name)
                                .font(.caption2)
                                .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }

        Section(settings.localized("typesetting.section.margins")) {
            sliderRow(settings.localized("typesetting.margin.top"), value: $typesetting.topMargin, range: 20...90, step: 4)
            sliderRow(settings.localized("typesetting.margin.bottom"), value: $typesetting.bottomMargin, range: 20...90, step: 4)
            sliderRow(settings.localized("typesetting.margin.leading"), value: $typesetting.leadingMargin, range: 16...64, step: 4)
            sliderRow(settings.localized("typesetting.margin.trailing"), value: $typesetting.trailingMargin, range: 16...64, step: 4)
        }
    }

    // MARK: - Category 3: Fonts

    @ViewBuilder
    private var fontControls: some View {
        scopeSection

        Section(settings.localized("typesetting.section.typography")) {
            Picker(settings.localized("design.font.cjk"), selection: $typesetting.fontStyle) {
                ForEach(FolioFontStyle.allCases) { f in
                    Text(settings.localized(f.localizationKey)).tag(f)
                }
            }
            Picker(settings.localized("design.font.latin"), selection: $typesetting.englishFontStyle) {
                ForEach(FolioFontStyle.allCases) { f in
                    Text(settings.localized(f.localizationKey)).tag(f)
                }
            }
            sliderRow(settings.localized("typesetting.font_size"), value: $typesetting.fontSize, range: 13...26, step: 0.5)
            sliderRow(settings.localized("typesetting.line_spacing"), value: $typesetting.lineSpacing, range: 2...20, step: 1)
            sliderRow(settings.localized("design.paragraph_spacing"), value: $typesetting.paragraphSpacing, range: 0...28, step: 2)
            sliderRow(settings.localized("typesetting.letter_spacing"), value: $typesetting.letterSpacing, range: 0...4, step: 0.5)
        }

        Section(settings.localized("typesetting.section.title")) {
            sliderRow(settings.localized("typesetting.title_size"), value: $typesetting.titleFontSize, range: 16...34, step: 1)
            sliderRow(settings.localized("typesetting.title_spacing"), value: $typesetting.titleSpacing, range: 8...44, step: 2)
        }
    }

    // MARK: - Category 4: Layout

    @ViewBuilder
    private var layoutControls: some View {
        scopeSection

        Section(settings.localized("typesetting.section.layout")) {
            Picker(settings.localized("typesetting.alignment"), selection: $typesetting.alignment) {
                ForEach(FolioTextAlignment.allCases) { a in
                    Text(settings.localized("alignment.\(a.rawValue)")).tag(a)
                }
            }
            .pickerStyle(.segmented)

            Picker(settings.localized("typesetting.vertical_position"), selection: $typesetting.verticalPosition) {
                ForEach(PoemVerticalPosition.allCases) { p in
                    Text(settings.localized("typesetting.vpos.\(p.rawValue)")).tag(p)
                }
            }
            .pickerStyle(.segmented)

            Toggle(settings.localized("typesetting.poem_new_page"), isOn: $typesetting.poemStartsOnNewPage)
        }
    }

    // MARK: - Category 5: Page Numbers

    @ViewBuilder
    private var pageNumberControls: some View {
        Section(settings.localized("typesetting.section.page_numbers")) {
            Toggle(settings.localized("typesetting.show_page_numbers"), isOn: $typesetting.showPageNumbers)
            if typesetting.showPageNumbers {
                Picker(settings.localized("typesetting.page_number_pos"), selection: $typesetting.pageNumberPosition) {
                    ForEach(PageNumberPosition.allCases) { p in
                        Text(settings.localized("typesetting.pnum.\(p.rawValue)")).tag(p)
                    }
                }
                Picker(settings.localized("design.page_number_style"), selection: $typesetting.pageNumberStyle) {
                    ForEach(PageNumberStyle.allCases) { s in
                        Text(s.format(1)).tag(s)
                    }
                }
                .pickerStyle(.segmented)
            }
            Toggle(settings.localized("typesetting.show_theme_prompt"), isOn: $typesetting.showThemePrompt)
        }
    }

    @ViewBuilder
    private var scopeSection: some View {
        let configurableNodes = collection.sortedItems.filter { $0.kind != .blankPage && $0.kind != .imageInsert }
        if !configurableNodes.isEmpty {
            Section(settings.localized("typesetting.section.scope")) {
                Picker(settings.localized("typesetting.scope"), selection: $selectedNodeID) {
                    Text(settings.localized("typesetting.scope.global")).tag(UUID?.none)
                    ForEach(configurableNodes) { node in
                        let label = node.kind == .poem
                            ? (node.poem?.title.isEmpty == false ? node.poem!.title : settings.localized("manuscripts.untitled"))
                            : (node.title.isEmpty ? settings.localized("node.kind.\(node.kind.rawValue)") : node.title)
                        Text(label).tag(UUID?.some(node.id))
                    }
                }
                .onChange(of: selectedNodeID) { _, newID in
                    loadTypesetting(for: newID)
                }

                if let id = selectedNodeID,
                   let node = configurableNodes.first(where: { $0.id == id }),
                   node.typesettingOverride != nil {
                    Button(settings.localized("typesetting.reset_override"), role: .destructive) {
                        node.typesettingOverride = nil
                        try? modelContext.save()
                        loadTypesetting(for: id)
                    }
                }
            }
        }
    }

    private func sliderRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                Text(String(format: step < 1 ? "%.1f pt" : "%.0f pt", value.wrappedValue))
                    .font(.caption)
                    .foregroundStyle(FolioColors.inkSecondary(colorScheme))
            }
            Slider(value: value, in: range, step: step)
        }
    }

    private func loadFromCollection() {
        hasLoaded = false
        coverStyle = collection.coverStyle
        title = collection.title
        subtitle = collection.subtitle
        authorName = collection.authorName
        loadTypesetting(for: selectedNodeID)
        hasLoaded = true
    }

    private func loadTypesetting(for nodeID: UUID?) {
        hasLoaded = false
        if let nodeID, let node = collection.sortedItems.first(where: { $0.id == nodeID }) {
            typesetting = node.typesettingOverride ?? collection.typesettingStyle
        } else {
            typesetting = collection.typesettingStyle
        }
        if case let .custom(w, h) = typesetting.bookTrimSize {
            customTrimW = w
            customTrimH = h
        }
        hasLoaded = true
    }

    private func persistAll() {
        collection.coverStyle = coverStyle
        collection.title = title
        collection.subtitle = subtitle
        collection.authorName = authorName
        if let nodeID = selectedNodeID,
           let node = collection.sortedItems.first(where: { $0.id == nodeID }) {
            node.typesettingOverride = typesetting
        } else {
            collection.typesettingStyle = typesetting
        }
        collection.updatedAt = Date()
        try? modelContext.save()
    }
}
