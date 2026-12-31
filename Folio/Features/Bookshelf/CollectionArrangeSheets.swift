import SwiftUI
import SwiftData
import PhotosUI
import FolioCore

// MARK: - Batch Select Poems Sheet

struct SelectPoemsSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \Poem.updatedAt, order: .reverse) private var allPoems: [Poem]

    let collection: Collection
    var isInitialSelection: Bool = false
    @State private var searchQuery: String = ""
    @State private var selectedIDs: [UUID] = []
    @AppStorage("manuscripts.sortOrder") private var sortOrderRaw: String = PoemSortOrder.updatedAt.rawValue
    @AppStorage("manuscripts.sortDirection.updatedAt") private var updatedAtDirectionRaw: String = PoemSortDirection.descending.rawValue
    @AppStorage("manuscripts.sortDirection.createdAt") private var createdAtDirectionRaw: String = PoemSortDirection.descending.rawValue
    @AppStorage("manuscripts.sortDirection.title") private var titleDirectionRaw: String = PoemSortDirection.ascending.rawValue

    private var includedIDs: Set<UUID> {
        Set(collection.items.compactMap { $0.kind == .poem ? $0.poem?.id : nil })
    }

    private var filteredPoems: [Poem] {
        let filtered = PoemService.filterPoems(allPoems, filter: .all, query: searchQuery)
        let order = PoemSortOrder(rawValue: sortOrderRaw) ?? .updatedAt
        let dirRaw: String
        switch order {
        case .updatedAt: dirRaw = updatedAtDirectionRaw
        case .createdAt: dirRaw = createdAtDirectionRaw
        case .title: dirRaw = titleDirectionRaw
        }
        let dir = PoemSortDirection(rawValue: dirRaw) ?? order.defaultDirection
        return PoemService.sortPoems(filtered, by: order, direction: dir)
    }

    var body: some View {
        NavigationStack {
            Group {
                if allPoems.isEmpty {
                    VStack(spacing: 10) {
                        Text(settings.localized("select_poems.empty"))
                            .font(.subheadline)
                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 36)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(filteredPoems) { poem in
                        let alreadyIncluded = includedIDs.contains(poem.id)
                        let selectionOrder = selectedIDs.firstIndex(of: poem.id).map { $0 + 1 }
                        Button {
                            guard !alreadyIncluded else { return }
                            if let idx = selectedIDs.firstIndex(of: poem.id) {
                                selectedIDs.remove(at: idx)
                            } else {
                                selectedIDs.append(poem.id)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                if alreadyIncluded {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                                } else if let order = selectionOrder {
                                    Text("\(order)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 22, height: 22)
                                        .background(FolioTheme.accentLiterary(for: colorScheme))
                                        .clipShape(Circle())
                                } else {
                                    Image(systemName: "circle")
                                        .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(poem.isUntitled ? settings.localized("manuscripts.untitled") : poem.title)
                                        .font(FolioTheme.font(settings.defaultFontStyle, size: 16))
                                        .foregroundStyle(alreadyIncluded ? FolioTheme.inkTertiary(for: colorScheme) : FolioTheme.inkPrimary(for: colorScheme))
                                    if alreadyIncluded {
                                        Text(settings.localized("select_poems.already_included"))
                                            .font(.caption2)
                                            .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                                    } else {
                                        let excerpt = poem.excerpt(maxLines: 1)
                                        if !excerpt.isEmpty {
                                            Text(excerpt)
                                                .font(.caption)
                                                .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                                                .lineLimit(1)
                                        }
                                    }
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(alreadyIncluded)
                    }
                    .searchable(text: $searchQuery, prompt: settings.localized("manuscripts.search.placeholder"))
                }
            }
            .navigationTitle(settings.localized("select_poems.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(settings.localized(isInitialSelection ? "select_poems.skip" : "manuscripts.cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localizedFormat("select_poems.add", selectedIDs.count)) {
                        let poemByID = Dictionary(uniqueKeysWithValues: allPoems.map { ($0.id, $0) })
                        let poemsToAdd = selectedIDs.compactMap { poemByID[$0] }
                        CollectionService.addPoems(poemsToAdd, to: collection, in: modelContext)
                        dismiss()
                    }
                    .disabled(selectedIDs.isEmpty)
                }
            }
        }
    }
}

// MARK: - Edit Non-Poem Node Sheet (Chapter, Preface, Dedication, ImageInsert, BlankPage, Afterword)

struct CollectionNodeEditorSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let node: CollectionItem

    @State private var title: String = ""
    @State private var textContent: String = ""
    @State private var imageData: Data?
    @State private var selectedPhotoItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Form {
                if node.kind == .blankPage {
                    Section {
                        Text(settings.localized("node.editor.blank_hint"))
                            .font(.subheadline)
                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                    }
                } else {
                    Section(settings.localized("node.editor.title")) {
                        TextField(
                            "",
                            text: $title,
                            prompt: Text(settings.localized("node.editor.title.placeholder"))
                        )
                    }

                    if node.kind == .imageInsert {
                        Section {
                            if let imageData, let uiImage = UIImage(data: imageData) {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxHeight: 240)
                                    .frame(maxWidth: .infinity)
                            }
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                Label(
                                    settings.localized(imageData == nil ? "node.editor.select_image" : "node.editor.change_image"),
                                    systemImage: "photo"
                                )
                            }
                            .onChange(of: selectedPhotoItem) { _, newItem in
                                Task {
                                    if let data = try? await newItem?.loadTransferable(type: Data.self) {
                                        imageData = data
                                    }
                                }
                            }
                        }
                    } else if node.kind != .chapter {
                        Section(settings.localized("node.editor.content")) {
                            TextEditor(text: $textContent)
                                .frame(minHeight: 200)
                                .font(FolioTheme.font(.songti, size: 16))
                        }
                    }
                }
            }
            .navigationTitle(settings.localized("node.kind.\(node.kind.rawValue)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(settings.localized("manuscripts.cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("collection.metadata.save")) {
                        CollectionService.updateNode(
                            node,
                            title: title,
                            textContent: textContent,
                            imageData: imageData,
                            in: modelContext
                        )
                        dismiss()
                    }
                }
            }
            .onAppear {
                title = node.title
                textContent = node.textContent
                imageData = node.imageData
            }
        }
    }
}

// MARK: - Arrangement Epigraph Override Sheet for a Poem Node

struct PoemNodeOverrideSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let node: CollectionItem
    @State private var epigraphOverride: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(
                        "",
                        text: $epigraphOverride,
                        prompt: Text(settings.localized("editor.metadata.epigraph.placeholder")),
                        axis: .vertical
                    )
                    .lineLimit(2...4)
                } header: {
                    Text(settings.localized("collection.arrange.poem_override"))
                } footer: {
                    Text(settings.localized("collection.arrange.poem_override_footer"))
                }
            }
            .navigationTitle(node.poem?.title.isEmpty == false ? node.poem!.title : settings.localized("manuscripts.untitled"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(settings.localized("manuscripts.cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("collection.metadata.save")) {
                        node.epigraphOverride = epigraphOverride
                        node.collection?.updatedAt = Date()
                        try? modelContext.save()
                        dismiss()
                    }
                }
            }
            .onAppear {
                epigraphOverride = node.epigraphOverride
            }
        }
        .presentationDetents([.medium])
    }
}
