import SwiftUI
import SwiftData
import FolioCore
import DesignSystem

private enum CollectionDetailMode: String, CaseIterable, Identifiable {
    case arrange
    case toc
    case preview

    var id: String { rawValue }
}

struct CollectionDetailView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dismiss) private var dismiss

    @Bindable var collection: Collection
    var initialOpenSelectPoems: Bool = false

    @State private var mode: CollectionDetailMode = .arrange
    @State private var didTriggerInitialSelect = false
    @State private var showEditMetadata = false
    @State private var showCoverEditor = false
    @State private var showTypesettingEditor = false
    @State private var showEditions = false
    @State private var showPDFExport = false
    @State private var showReader = false
    @State private var showDeleteConfirm = false
    @State private var showSelectPoems = false
    @State private var editingNode: CollectionItem?
    @State private var overridePoemNode: CollectionItem?
    @State private var newPoemForCollection: Poem?
    @State private var isBatchSelecting = false
    @State private var selectedNodeIDs: Set<UUID> = []

    private var tocEntries: [TableOfContentsEntry] {
        CollectionService.generateTableOfContents(
            for: collection,
            untitledLabel: settings.localized("manuscripts.untitled"),
            prefaceLabel: settings.localized("node.kind.preface"),
            dedicationLabel: settings.localized("node.kind.dedication"),
            afterwordLabel: settings.localized("node.kind.afterword")
        )
    }

    var body: some View {
        ZStack {
            FolioTheme.paperBackground(for: colorScheme)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                collectionHeader
                    .padding(.horizontal, FolioSpacing.lg)
                    .padding(.vertical, FolioSpacing.sm)

                FolioHairline()

                if horizontalSizeClass == .regular {
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            FolioSegmentedBar(
                                items: [CollectionDetailMode.arrange, .toc],
                                selection: $mode
                            ) { tab in
                                settings.localized("collection.detail.\(tab.rawValue)")
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 10)
                            .padding(.bottom, 10)

                            FolioHairline()

                            if mode == .toc {
                                tocView
                            } else {
                                arrangeView
                            }
                        }
                        .frame(maxWidth: 420)

                        Rectangle()
                            .fill(FolioColors.hairline(colorScheme))
                            .frame(width: 0.5)

                        previewView
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    modePicker
                        .padding(.horizontal, 20)
                        .padding(.top, 10)
                        .padding(.bottom, 10)

                    FolioHairline()

                    switch mode {
                    case .arrange:
                        arrangeView
                    case .toc:
                        tocView
                    case .preview:
                        previewView
                    }
                }
            }
        }
        .navigationTitle(collection.title.isEmpty ? settings.localized("manuscripts.untitled") : collection.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showReader = true
                } label: {
                    Image(systemName: "book")
                }
                .accessibilityLabel(settings.localized("bookshelf.read"))

                Menu {
                    Button {
                        showCoverEditor = true
                    } label: {
                        Label(settings.localized("cover.editor.title"), systemImage: "paintbrush")
                    }

                    Button {
                        showTypesettingEditor = true
                    } label: {
                        Label(settings.localized("typesetting.editor.title"), systemImage: "textformat")
                    }

                    Button {
                        showEditions = true
                    } label: {
                        Label(settings.localized("edition.list.title"), systemImage: "checkmark.seal")
                    }

                    Button {
                        showPDFExport = true
                    } label: {
                        Label(settings.localized("pdf.export.title"), systemImage: "square.and.arrow.up")
                    }

                    Button {
                        showEditMetadata = true
                    } label: {
                        Label(settings.localized("bookshelf.edit"), systemImage: "pencil")
                    }

                    Button {
                        CollectionService.duplicateCollection(
                            collection,
                            copySuffix: settings.localized("bookshelf.copy_suffix"),
                            in: modelContext
                        )
                    } label: {
                        Label(settings.localized("bookshelf.duplicate"), systemImage: "plus.square.on.square")
                    }

                    Divider()

                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label(settings.localized("bookshelf.delete"), systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showEditMetadata) {
            CollectionMetadataSheet(collection: collection)
        }
        .sheet(isPresented: $showCoverEditor) {
            BookDesignStudioView(collection: collection, initialCategory: .cover)
        }
        .sheet(isPresented: $showTypesettingEditor) {
            BookDesignStudioView(collection: collection, initialCategory: .paper)
        }
        .sheet(isPresented: $showEditions) {
            EditionListView(collection: collection)
        }
        .sheet(isPresented: $showPDFExport) {
            CollectionShareSheet(collection: collection)
        }
        .navigationDestination(isPresented: $showReader) {
            BookReaderView(collection: collection)
        }
        .onAppear {
            if initialOpenSelectPoems && !didTriggerInitialSelect {
                didTriggerInitialSelect = true
                showSelectPoems = true
            }
        }
        .sheet(isPresented: $showSelectPoems) {
            SelectPoemsSheet(collection: collection, isInitialSelection: initialOpenSelectPoems)
        }
        .sheet(item: $editingNode) { node in
            CollectionNodeEditorSheet(node: node)
        }
        .sheet(item: $overridePoemNode) { node in
            PoemNodeOverrideSheet(node: node)
        }
        .navigationDestination(item: $newPoemForCollection) { poem in
            PoemEditorView(poem: poem, isNewDraft: false)
        }
        .alert(settings.localized("bookshelf.delete.confirm.title"), isPresented: $showDeleteConfirm) {
            Button(settings.localized("bookshelf.delete"), role: .destructive) {
                CollectionService.deleteCollection(collection, in: modelContext)
                dismiss()
            }
            Button(settings.localized("manuscripts.cancel"), role: .cancel) {}
        } message: {
            Text(settings.localized("bookshelf.delete.confirm.message"))
        }
    }

    // MARK: - Collection Header (Demo-aligned centered cover + dual action buttons)

    private var collectionHeader: some View {
        VStack(spacing: FolioSpacing.md) {
            BookCoverView(
                title: collection.title,
                subtitle: collection.subtitle,
                authorName: collection.authorName,
                coverStyle: collection.coverStyle,
                untitledLabel: settings.localized("manuscripts.untitled")
            )
            .frame(width: 140)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.25 : 0.08), radius: 6, x: 2, y: 4)
            .onTapGesture {
                showCoverEditor = true
            }

            VStack(spacing: 6) {
                Text(collection.title.isEmpty ? settings.localized("manuscripts.untitled") : collection.title)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(FolioColors.inkPrimary(colorScheme))
                    .multilineTextAlignment(.center)

                let metaParts = [
                    collection.authorName.isEmpty ? nil : collection.authorName,
                    settings.localizedFormat("bookshelf.item_count", collection.items.count)
                ].compactMap { $0 }
                Text(metaParts.joined(separator: " · "))
                    .font(.system(size: 13))
                    .foregroundStyle(FolioColors.inkSecondary(colorScheme))
            }

            HStack(spacing: 10) {
                Button {
                    showReader = true
                } label: {
                    Text(settings.localized("bookshelf.read"))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(FolioPrimaryButtonStyle())

                Button {
                    showSelectPoems = true
                } label: {
                    Label(settings.localized("collection.arrange.add_poems"), systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(FolioPrimaryButtonStyle(isSecondary: true))
            }

            // Direct visible entry points for Cover Design, Typesetting, Editions, and Share/PDF
            HStack(spacing: 0) {
                quickToolButton(icon: "paintbrush", label: settings.localized("cover.editor.title")) {
                    showCoverEditor = true
                }
                quickToolButton(icon: "textformat", label: settings.localized("typesetting.editor.title")) {
                    showTypesettingEditor = true
                }
                quickToolButton(icon: "checkmark.seal", label: settings.localized("edition.list.title")) {
                    showEditions = true
                }
                quickToolButton(icon: "square.and.arrow.up", label: settings.localized("pdf.export.title")) {
                    showPDFExport = true
                }
            }
            .padding(.top, 4)
        }
        .padding(.top, 4)
    }

    private func quickToolButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                Text(label)
                    .font(.caption2)
                    .lineLimit(1)
            }
            .foregroundStyle(FolioColors.inkSecondary(colorScheme))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Mode Picker

    private var modePicker: some View {
        HStack(spacing: 24) {
            ForEach(CollectionDetailMode.allCases) { tab in
                let isSelected = mode == tab
                Button {
                    mode = tab
                } label: {
                    VStack(spacing: 6) {
                        Text(settings.localized("collection.detail.\(tab.rawValue)"))
                            .font(FolioTheme.font(.systemSans, size: 14, weight: isSelected ? .medium : .regular))
                            .foregroundStyle(isSelected ? FolioTheme.inkPrimary(for: colorScheme) : FolioTheme.inkSecondary(for: colorScheme))
                        Rectangle()
                            .fill(isSelected ? FolioTheme.accentLiterary(for: colorScheme) : .clear)
                            .frame(height: 1.5)
                    }
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    // MARK: - Arrange View

    private var arrangeView: some View {
        VStack(spacing: 0) {
            arrangeActionBar
                .padding(.horizontal, 20)
                .padding(.vertical, 12)

            Rectangle()
                .fill(FolioTheme.hairline(for: colorScheme))
                .frame(height: 0.5)

            if collection.sortedItems.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "list.bullet.indent")
                        .font(.system(size: 28, weight: .ultraLight))
                        .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                    Text(settings.localized("collection.arrange.empty.title"))
                        .font(FolioTheme.font(.songti, size: 18))
                        .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                    Text(settings.localized("collection.arrange.empty.subtitle"))
                        .font(.subheadline)
                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                    Spacer()
                }
            } else {
                List {
                    ForEach(collection.sortedItems) { item in
                        arrangeRow(for: item)
                            .listRowBackground(FolioTheme.paperBackground(for: colorScheme))
                            .listRowSeparatorTint(FolioTheme.hairline(for: colorScheme))
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    CollectionService.removeNode(item, from: collection, in: modelContext)
                                } label: {
                                    Label(settings.localized("collection.arrange.remove"), systemImage: "minus.circle")
                                }
                            }
                            .contextMenu {
                                if item.kind == .poem {
                                    Button {
                                        overridePoemNode = item
                                    } label: {
                                        Label(settings.localized("collection.arrange.poem_override"), systemImage: "quote.opening")
                                    }
                                } else if item.kind != .blankPage {
                                    Button {
                                        editingNode = item
                                    } label: {
                                        Label(settings.localized("bookshelf.edit"), systemImage: "pencil")
                                    }
                                }

                                if item.kind != .chapter {
                                    let chapters = CollectionService.chapters(in: collection)
                                    if !chapters.isEmpty {
                                        Menu(settings.localized("collection.arrange.move_to_chapter")) {
                                            Button(settings.localized("collection.arrange.top_level")) {
                                                CollectionService.moveNode(item, toChapter: nil, in: collection, in: modelContext)
                                            }
                                            ForEach(chapters) { chapter in
                                                Button(chapter.title.isEmpty ? settings.localized("node.kind.chapter") : chapter.title) {
                                                    CollectionService.moveNode(item, toChapter: chapter, in: collection, in: modelContext)
                                                }
                                            }
                                        }
                                    }
                                }

                                Button(role: .destructive) {
                                    CollectionService.removeNode(item, from: collection, in: modelContext)
                                } label: {
                                    Label(settings.localized("collection.arrange.remove"), systemImage: "minus.circle")
                                }
                            }
                    }
                    .onMove { offsets, destination in
                        CollectionService.moveNodes(in: collection, fromOffsets: offsets, toOffset: destination, in: modelContext)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .environment(\.editMode, .constant(.active))

                if isBatchSelecting {
                    batchArrangeBar
                }
            }
        }
    }

    private var batchArrangeBar: some View {
        let selectedItems = collection.sortedItems.filter { selectedNodeIDs.contains($0.id) }
        let chapters = CollectionService.chapters(in: collection)
        return VStack(spacing: 0) {
            FolioHairline()
            HStack(spacing: 16) {
                if !chapters.isEmpty {
                    Menu(settings.localized("collection.arrange.move_to_chapter")) {
                        Button(settings.localized("collection.arrange.top_level")) {
                            CollectionService.moveNodes(selectedItems, toChapter: nil, in: collection, in: modelContext)
                            selectedNodeIDs.removeAll()
                            isBatchSelecting = false
                        }
                        ForEach(chapters) { ch in
                            Button(ch.title.isEmpty ? settings.localized("node.kind.chapter") : ch.title) {
                                CollectionService.moveNodes(selectedItems, toChapter: ch, in: collection, in: modelContext)
                                selectedNodeIDs.removeAll()
                                isBatchSelecting = false
                            }
                        }
                    }
                    .font(.subheadline)
                    .disabled(selectedNodeIDs.isEmpty)
                }

                Spacer()

                Button(role: .destructive) {
                    CollectionService.removeNodes(selectedItems, from: collection, in: modelContext)
                    selectedNodeIDs.removeAll()
                    isBatchSelecting = false
                } label: {
                    Text(settings.localizedFormat("collection.arrange.batch_remove", selectedNodeIDs.count))
                        .font(.subheadline)
                }
                .disabled(selectedNodeIDs.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(FolioColors.paper(colorScheme))
        }
    }

    private var arrangeActionBar: some View {
        HStack(spacing: 12) {
            Button {
                showSelectPoems = true
            } label: {
                Label(settings.localized("collection.arrange.add_poems"), systemImage: "doc.badge.plus")
                    .font(.subheadline)
                    .foregroundStyle(FolioTheme.accentLiterary(for: colorScheme))
            }
            .buttonStyle(.plain)

            Spacer()

            if !collection.items.isEmpty {
                Button {
                    isBatchSelecting.toggle()
                    if !isBatchSelecting { selectedNodeIDs.removeAll() }
                } label: {
                    Text(settings.localized(isBatchSelecting ? "editor.metadata.done" : "manuscripts.select"))
                        .font(.subheadline)
                        .foregroundStyle(FolioColors.accent(colorScheme))
                }
                .buttonStyle(.plain)
            }

            Menu {
                Button(settings.localized("collection.arrange.new_poem")) {
                    let poem = Poem()
                    modelContext.insert(poem)
                    PoemService.addPoem(poem, to: collection, in: modelContext)
                    newPoemForCollection = poem
                }
                Divider()
                ForEach([
                    CollectionItemKind.chapter,
                    .titlePage,
                    .preface,
                    .dedication,
                    .imageInsert,
                    .blankPage,
                    .afterword
                ], id: \.self) { kind in
                    Button(settings.localized("node.kind.\(kind.rawValue)")) {
                        let newNode = CollectionService.addNode(
                            kind: kind,
                            title: kind == .chapter ? settings.localized("node.kind.chapter") : "",
                            to: collection,
                            in: modelContext
                        )
                        if kind != .blankPage {
                            editingNode = newNode
                        }
                    }
                }
            } label: {
                Label(settings.localized("collection.arrange.add_node"), systemImage: "plus")
                    .font(.subheadline)
                    .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
            }
        }
    }

    private func arrangeRow(for item: CollectionItem) -> some View {
        HStack(spacing: 12) {
            if isBatchSelecting {
                Image(systemName: selectedNodeIDs.contains(item.id) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(
                        selectedNodeIDs.contains(item.id)
                        ? FolioColors.accent(colorScheme)
                        : FolioColors.inkTertiary(colorScheme)
                    )
            }

            nodeBadge(for: item.kind)

            VStack(alignment: .leading, spacing: 3) {
                Text(displayTitle(for: item))
                    .font(FolioTheme.font(settings.defaultFontStyle, size: item.kind == .chapter ? 16 : 15, weight: item.kind == .chapter ? .medium : .regular))
                    .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))

                if item.kind == .poem, let excerpt = item.poem?.excerpt(maxLines: 1), !excerpt.isEmpty {
                    Text(excerpt)
                        .font(.caption)
                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                        .lineLimit(1)
                } else if !item.textContent.isEmpty {
                    Text(item.textContent)
                        .font(.caption)
                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                        .lineLimit(1)
                }
            }

            Spacer()
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if isBatchSelecting {
                if selectedNodeIDs.contains(item.id) {
                    selectedNodeIDs.remove(item.id)
                } else {
                    selectedNodeIDs.insert(item.id)
                }
            } else if item.kind == .poem {
                overridePoemNode = item
            } else {
                editingNode = item
            }
        }
    }

    private func nodeBadge(for kind: CollectionItemKind) -> some View {
        Text(settings.localized("node.kind.\(kind.rawValue)"))
            .font(.caption2)
            .foregroundStyle(kind == .chapter ? FolioTheme.accentLiterary(for: colorScheme) : FolioTheme.inkSecondary(for: colorScheme))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(FolioTheme.surfaceSecondary(for: colorScheme))
            )
    }

    private func displayTitle(for item: CollectionItem) -> String {
        switch item.kind {
        case .poem:
            let raw = item.poem?.title ?? item.title
            return raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? settings.localized("manuscripts.untitled")
                : raw
        case .chapter:
            return item.title.isEmpty ? settings.localized("node.kind.chapter") : item.title
        case .titlePage, .preface, .dedication, .afterword, .imageInsert, .blankPage:
            return item.title.isEmpty ? settings.localized("node.kind.\(item.kind.rawValue)") : item.title
        }
    }

    // MARK: - Table of Contents View

    private var tocView: some View {
        Group {
            if tocEntries.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Text(settings.localized("toc.empty"))
                        .font(.subheadline)
                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                    Spacer()
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(settings.localized("toc.title"))
                            .font(FolioTheme.font(.songti, size: 22, weight: .medium))
                            .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                            .padding(.bottom, 8)

                        ForEach(tocEntries) { entry in
                            HStack(alignment: .firstTextBaseline) {
                                if entry.kind == .chapter, let num = entry.chapterNumber {
                                    Text(settings.localizedFormat("toc.chapter_prefix", num, entry.title))
                                        .font(FolioTheme.font(.songti, size: 17, weight: .medium))
                                        .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                                } else {
                                    Text(entry.title)
                                        .font(FolioTheme.font(.songti, size: 15))
                                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                                        .padding(.leading, CGFloat(entry.indentLevel) * 20)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .padding(28)
                }
            }
        }
    }

    // MARK: - Basic Sequential Preview View

    private var previewView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                // Title Page
                VStack(alignment: .leading, spacing: 10) {
                    Text(collection.title.isEmpty ? settings.localized("manuscripts.untitled") : collection.title)
                        .font(FolioTheme.font(collection.coverStyle.fontStyle, size: 28, weight: .medium))
                        .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                    if !collection.subtitle.isEmpty {
                        Text(collection.subtitle)
                            .font(FolioTheme.font(collection.coverStyle.fontStyle, size: 16))
                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                    }
                    if !collection.authorName.isEmpty {
                        Text(collection.authorName)
                            .font(FolioTheme.font(collection.coverStyle.fontStyle, size: 14))
                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                            .padding(.top, 6)
                    }
                    if !collection.summary.isEmpty {
                        Text(collection.summary)
                            .font(.subheadline)
                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                            .padding(.top, 10)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 12)

                if collection.sortedItems.isEmpty {
                    Text(settings.localized("preview.empty"))
                        .font(.subheadline)
                        .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                } else {
                    ForEach(collection.sortedItems) { item in
                        Rectangle()
                            .fill(FolioTheme.hairline(for: colorScheme))
                            .frame(height: 0.5)

                        previewNode(item)
                    }
                }
            }
            .padding(28)
        }
    }

    @ViewBuilder
    private func previewNode(_ item: CollectionItem) -> some View {
        switch item.kind {
        case .chapter:
            Text(item.title.isEmpty ? settings.localized("node.kind.chapter") : item.title)
                .font(FolioTheme.font(.songti, size: 21, weight: .medium))
                .foregroundStyle(FolioTheme.accentLiterary(for: colorScheme))
                .padding(.vertical, 12)

        case .poem:
            if let poem = item.poem {
                VStack(alignment: .leading, spacing: 14) {
                    Text(poem.isUntitled ? settings.localized("manuscripts.untitled") : poem.title)
                        .font(FolioTheme.font(settings.defaultFontStyle, size: 20, weight: .medium))
                        .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))

                    if !poem.epigraph.isEmpty {
                        Text(poem.epigraph)
                            .font(FolioTheme.font(settings.defaultFontStyle, size: 13))
                            .italic()
                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                    }

                    Text(poem.body)
                        .font(FolioTheme.font(settings.defaultFontStyle, size: 16))
                        .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                        .lineSpacing(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

        case .titlePage, .preface, .dedication, .afterword:
            VStack(alignment: .leading, spacing: 12) {
                Text(item.title.isEmpty ? settings.localized("node.kind.\(item.kind.rawValue)") : item.title)
                    .font(FolioTheme.font(.songti, size: 18, weight: .medium))
                    .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                if !item.textContent.isEmpty {
                    Text(item.textContent)
                        .font(FolioTheme.font(.songti, size: 15))
                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                        .lineSpacing(7)
                }
            }

        case .imageInsert:
            VStack(alignment: .leading, spacing: 8) {
                if let data = item.imageData, let uiImage = UIImage(data: data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 280)
                }
                if !item.title.isEmpty {
                    Text(item.title)
                        .font(.caption)
                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                }
            }

        case .blankPage:
            Text(settings.localized("preview.blank_page"))
                .font(.caption)
                .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 24)
        }
    }
}
