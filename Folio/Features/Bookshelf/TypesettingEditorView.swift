import SwiftUI
import SwiftData
import FolioCore

struct TypesettingEditorView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @Bindable var collection: Collection

    @State private var selectedScopeItemID: UUID? // nil = global collection style
    @State private var style: TypesettingStyle = .default
    @State private var hasLoaded = false

    private let paperPresets: [(name: String, paper: String, text: String)] = [
        ("宣白", "#FCFBF8", "#1E1D1A"),
        ("米黄", "#F6F1E6", "#23201B"),
        ("青灰", "#EEF1EE", "#1E2220"),
        ("墨黑", "#171615", "#EAE6DF")
    ]

    private var poemItems: [CollectionItem] {
        collection.sortedItems.filter { $0.kind == .poem && $0.poem != nil }
    }

    private var previewPage: BookPage {
        let previewSize = CGSize(width: 340, height: 460)
        var targetInput = PaginationBookInput(
            collection: collection,
            untitledLabel: settings.localized("manuscripts.untitled")
        )
        // Ensure live editing style is reflected immediately in preview
        if selectedScopeItemID == nil {
            targetInput = PaginationBookInput(
                title: targetInput.title,
                subtitle: targetInput.subtitle,
                authorName: targetInput.authorName,
                summary: targetInput.summary,
                coverStyle: targetInput.coverStyle,
                typesettingStyle: style,
                items: targetInput.items
            )
        }
        let paginated = PaginationEngine.paginate(
            input: targetInput,
            pageSize: previewSize,
            labels: PaginationLabels(
                untitled: settings.localized("manuscripts.untitled"),
                preface: settings.localized("node.kind.preface"),
                dedication: settings.localized("node.kind.dedication"),
                afterword: settings.localized("node.kind.afterword"),
                tableOfContents: settings.localized("toc.title"),
                chapterFormat: settings.localized("toc.chapter_prefix")
            )
        )
        if let itemId = selectedScopeItemID,
           let idx = paginated.pageIndex(for: itemId) {
            return paginated.pages[idx]
        }
        if let firstPoem = paginated.pages.first(where: {
            if case .poem = $0.kind { return true }
            return false
        }) {
            return firstPoem
        }
        return paginated.pages.first ?? BookPage(id: 0, pageNumber: 1, kind: .blankPage(style: style))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Live Typeset Page Preview
                ZStack {
                    FolioTheme.surfaceSecondary(for: colorScheme)
                    BookPageView(
                        page: previewPage,
                        bookTitle: collection.title,
                        bookSubtitle: collection.subtitle,
                        bookAuthor: collection.authorName,
                        coverStyle: collection.coverStyle,
                        baseTypesetting: style,
                        readerPreferences: .default,
                        untitledLabel: settings.localized("manuscripts.untitled"),
                        tocTitleLabel: settings.localized("toc.title"),
                        chapterFormat: settings.localized("toc.chapter_prefix")
                    )
                    .frame(width: 205, height: 270)
                    .overlay(
                        Rectangle()
                            .strokeBorder(FolioTheme.hairline(for: colorScheme), lineWidth: 0.75)
                    )
                    .padding(.vertical, 12)
                }
                .frame(maxWidth: .infinity)

                Rectangle()
                    .fill(FolioTheme.hairline(for: colorScheme))
                    .frame(height: 0.5)

                Form {
                    if !poemItems.isEmpty {
                        Section(settings.localized("typesetting.section.scope")) {
                            Picker(settings.localized("typesetting.scope"), selection: $selectedScopeItemID) {
                                Text(settings.localized("typesetting.scope.global")).tag(UUID?.none)
                                ForEach(poemItems) { item in
                                    let title = item.poem?.title.isEmpty == false ? item.poem!.title : settings.localized("manuscripts.untitled")
                                    Text(title).tag(UUID?.some(item.id))
                                }
                            }
                            .onChange(of: selectedScopeItemID) { _, newID in
                                loadStyle(for: newID)
                            }

                            if let itemID = selectedScopeItemID,
                               let item = poemItems.first(where: { $0.id == itemID }),
                               item.typesettingOverride != nil {
                                Button(settings.localized("typesetting.reset_override"), role: .destructive) {
                                    item.typesettingOverride = nil
                                    try? modelContext.save()
                                    loadStyle(for: itemID)
                                }
                            }
                        }
                    }

                    Section(settings.localized("typesetting.section.typography")) {
                        Picker(settings.localized("typesetting.font"), selection: $style.fontStyle) {
                            ForEach(FolioFontStyle.allCases) { font in
                                Text(settings.localized(font.localizationKey)).tag(font)
                            }
                        }

                        labeledSlider(settings.localized("typesetting.font_size"), value: $style.fontSize, range: 13...26, step: 0.5, unit: "pt")
                        labeledSlider(settings.localized("typesetting.line_spacing"), value: $style.lineSpacing, range: 2...20, step: 1, unit: "pt")
                        labeledSlider(settings.localized("typesetting.letter_spacing"), value: $style.letterSpacing, range: 0...4, step: 0.5, unit: "pt")
                    }

                    Section(settings.localized("typesetting.section.title")) {
                        labeledSlider(settings.localized("typesetting.title_size"), value: $style.titleFontSize, range: 16...34, step: 1, unit: "pt")
                        labeledSlider(settings.localized("typesetting.title_spacing"), value: $style.titleSpacing, range: 8...44, step: 2, unit: "pt")
                    }

                    Section(settings.localized("typesetting.section.paper")) {
                        HStack(spacing: 14) {
                            ForEach(paperPresets, id: \.paper) { preset in
                                Button {
                                    style.paperColorHex = preset.paper
                                    style.textColorHex = preset.text
                                    persistStyle()
                                } label: {
                                    VStack(spacing: 4) {
                                        Circle()
                                            .fill(Color(hex: preset.paper))
                                            .frame(width: 28, height: 28)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(
                                                        style.paperColorHex == preset.paper
                                                        ? FolioTheme.accentLiterary(for: colorScheme)
                                                        : FolioTheme.hairline(for: colorScheme),
                                                        lineWidth: style.paperColorHex == preset.paper ? 2 : 0.75
                                                    )
                                            )
                                        Text(preset.name)
                                            .font(.caption2)
                                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    Section(settings.localized("typesetting.section.layout")) {
                        Picker(settings.localized("typesetting.alignment"), selection: $style.alignment) {
                            ForEach(FolioTextAlignment.allCases) { align in
                                Text(settings.localized("alignment.\(align.rawValue)")).tag(align)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker(settings.localized("typesetting.vertical_position"), selection: $style.verticalPosition) {
                            ForEach(PoemVerticalPosition.allCases) { pos in
                                Text(settings.localized("typesetting.vpos.\(pos.rawValue)")).tag(pos)
                            }
                        }
                        .pickerStyle(.segmented)

                        Toggle(settings.localized("typesetting.poem_new_page"), isOn: $style.poemStartsOnNewPage)
                    }

                    Section(settings.localized("typesetting.section.margins")) {
                        labeledSlider(settings.localized("typesetting.margin.top"), value: $style.topMargin, range: 20...90, step: 4, unit: "pt")
                        labeledSlider(settings.localized("typesetting.margin.bottom"), value: $style.bottomMargin, range: 20...90, step: 4, unit: "pt")
                        labeledSlider(settings.localized("typesetting.margin.leading"), value: $style.leadingMargin, range: 16...64, step: 4, unit: "pt")
                        labeledSlider(settings.localized("typesetting.margin.trailing"), value: $style.trailingMargin, range: 16...64, step: 4, unit: "pt")
                    }

                    Section(settings.localized("typesetting.section.page_numbers")) {
                        Toggle(settings.localized("typesetting.show_page_numbers"), isOn: $style.showPageNumbers)
                        if style.showPageNumbers {
                            Picker(settings.localized("typesetting.page_number_pos"), selection: $style.pageNumberPosition) {
                                ForEach(PageNumberPosition.allCases) { pos in
                                    Text(settings.localized("typesetting.pnum.\(pos.rawValue)")).tag(pos)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(settings.localized("typesetting.editor.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        persistStyle()
                        dismiss()
                    }
                }
            }
            .onAppear {
                loadStyle(for: nil)
                hasLoaded = true
            }
            .onChange(of: style) { _, _ in
                if hasLoaded { persistStyle() }
            }
        }
    }

    private func labeledSlider(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                Text("\(String(format: step < 1 ? "%.1f" : "%.0f", value.wrappedValue)) \(unit)")
                    .font(.caption)
                    .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
            }
            Slider(value: value, in: range, step: step)
        }
    }

    private func loadStyle(for itemID: UUID?) {
        hasLoaded = false
        if let itemID, let item = poemItems.first(where: { $0.id == itemID }) {
            style = item.typesettingOverride ?? collection.typesettingStyle
        } else {
            style = collection.typesettingStyle
        }
        hasLoaded = true
    }

    private func persistStyle() {
        if let itemID = selectedScopeItemID,
           let item = poemItems.first(where: { $0.id == itemID }) {
            item.typesettingOverride = style
        } else {
            collection.typesettingStyle = style
        }
        collection.updatedAt = Date()
        try? modelContext.save()
    }
}
