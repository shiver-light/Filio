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
    @State private var selectedIDs: Set<UUID> = []

    private var includedIDs: Set<UUID> {
        Set(collection.items.compactMap { $0.kind == .poem ? $0.poem?.id : nil })
    }

    private var filteredPoems: [Poem] {
        PoemService.filterPoems(allPoems, filter: .all, query: searchQuery)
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
                        let isSelected = selectedIDs.contains(poem.id)
                        Button {
                            guard !alreadyIncluded else { return }
                            if isSelected {
                                selectedIDs.remove(poem.id)
                            } else {
                                selectedIDs.insert(poem.id)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: alreadyIncluded ? "checkmark.circle.fill" : (isSelected ? "checkmark.circle.fill" : "circle"))
                                    .foregroundStyle(
                                        alreadyIncluded
                                        ? FolioTheme.inkTertiary(for: colorScheme)
                                        : (isSelected ? FolioTheme.accentLiterary(for: colorScheme) : FolioTheme.inkTertiary(for: colorScheme))
                                    )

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
                        let poemsToAdd = allPoems.filter { selectedIDs.contains($0.id) }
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
