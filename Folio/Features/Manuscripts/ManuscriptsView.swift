import SwiftUI
import SwiftData
import FolioCore
import DesignSystem

private enum ManuscriptDestination: Hashable {
    case editor(Poem, isNew: Bool)
}

struct ManuscriptsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @Query(sort: \Poem.updatedAt, order: .reverse) private var poems: [Poem]

    @State private var searchQuery: String = ""
    @State private var selectedFilter: PoemFilter = .all
    @AppStorage("manuscripts.sortOrder") private var sortOrderRaw: String = PoemSortOrder.updatedAt.rawValue
    @AppStorage("manuscripts.sortDirection") private var sortDirectionRaw: String = PoemSortDirection.descending.rawValue
    @State private var navigationPath: [ManuscriptDestination] = []
    @State private var selectedSplitPoem: Poem?
    @State private var splitIsNewDraft: Bool = false

    @State private var isSelecting: Bool = false
    @State private var selectedPoemIDs: [UUID] = []
    @State private var poemToDelete: Poem?
    @State private var poemToCollect: Poem?
    @State private var showBatchDeleteConfirm: Bool = false
    @State private var showBatchCollectSheet: Bool = false
    @FocusState private var isSearchFocused: Bool

    private var sortOrder: PoemSortOrder {
        PoemSortOrder(rawValue: sortOrderRaw) ?? .updatedAt
    }

    private var sortDirection: PoemSortDirection {
        PoemSortDirection(rawValue: sortDirectionRaw) ?? sortOrder.defaultDirection
    }

    private var filteredPoems: [Poem] {
        let filtered = PoemService.filterPoems(poems, filter: selectedFilter, query: searchQuery)
        return PoemService.sortPoems(filtered, by: sortOrder, direction: sortDirection)
    }

    private var selectedPoems: [Poem] {
        let poemByID = Dictionary(uniqueKeysWithValues: poems.map { ($0.id, $0) })
        return selectedPoemIDs.compactMap { poemByID[$0] }
    }

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                NavigationSplitView {
                    manuscriptListBody
                        .toolbar(.hidden, for: .navigationBar)
                } detail: {
                    if let poem = selectedSplitPoem {
                        PoemEditorView(poem: poem, isNewDraft: splitIsNewDraft)
                            .id(poem.id)
                    } else {
                        ZStack {
                            FolioColors.paper(colorScheme)
                                .ignoresSafeArea()
                            FolioEmptyStateView(
                                systemImage: "pencil.line",
                                title: settings.localized("manuscripts.empty.title"),
                                subtitle: settings.localized("manuscripts.empty.subtitle"),
                                actionTitle: settings.localized("manuscripts.new"),
                                action: createAndOpenPoem
                            )
                        }
                    }
                }
            } else {
                NavigationStack(path: $navigationPath) {
                    manuscriptListBody
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(for: ManuscriptDestination.self) { dest in
                            switch dest {
                            case .editor(let poem, let isNew):
                                PoemEditorView(poem: poem, isNewDraft: isNew)
                            }
                        }
                }
            }
        }
        .sheet(item: $poemToCollect) { poem in
            CollectPoemSheet(poem: poem)
        }
        .sheet(isPresented: $showBatchCollectSheet) {
            BatchCollectPoemsSheet(poems: selectedPoems) {
                isSelecting = false
                selectedPoemIDs.removeAll()
            }
        }
        .alert(
            settings.localized("manuscripts.delete.confirm.title"),
            isPresented: Binding(
                get: { poemToDelete != nil },
                set: { if !$0 { poemToDelete = nil } }
            ),
            presenting: poemToDelete
        ) { poem in
            Button(settings.localized("manuscripts.delete"), role: .destructive) {
                if selectedSplitPoem?.id == poem.id {
                    selectedSplitPoem = nil
                }
                PoemService.deletePoem(poem, in: modelContext)
                poemToDelete = nil
            }
            Button(settings.localized("manuscripts.cancel"), role: .cancel) {
                poemToDelete = nil
            }
        } message: { poem in
            if poem.collections.isEmpty {
                Text(settings.localized("manuscripts.delete.confirm.message"))
            } else {
                let names = poem.collections.map {
                    $0.title.isEmpty ? settings.localized("manuscripts.untitled") : $0.title
                }.joined(separator: "、")
                Text(settings.localizedFormat("manuscripts.delete.confirm.referenced", names))
            }
        }
        .alert(
            settings.localizedFormat("manuscripts.batch_delete.title", selectedPoemIDs.count),
            isPresented: $showBatchDeleteConfirm
        ) {
            Button(settings.localized("manuscripts.delete"), role: .destructive) {
                if let current = selectedSplitPoem, selectedPoemIDs.contains(current.id) {
                    selectedSplitPoem = nil
                }
                PoemService.deletePoems(selectedPoems, in: modelContext)
                selectedPoemIDs.removeAll()
                isSelecting = false
            }
            Button(settings.localized("manuscripts.cancel"), role: .cancel) {}
        } message: {
            Text(settings.localized("manuscripts.batch_delete.message"))
        }
    }

    private var manuscriptListBody: some View {
        ZStack {
            FolioColors.paper(colorScheme)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .padding(.bottom, 12)

                searchBar
                    .padding(.horizontal, 24)
                    .padding(.top, 4)

                HStack(alignment: .center) {
                    FolioSegmentedBar(
                        items: PoemFilter.allCases,
                        selection: $selectedFilter
                    ) { filter in
                        if filter == .all {
                            return "\(settings.localized("manuscripts.filter.all")) \(poems.count)"
                        }
                        return settings.localized("manuscripts.filter.\(filter.rawValue)")
                    }

                    Menu {
                        Section(settings.localized("manuscripts.sort.section.by")) {
                            ForEach(PoemSortOrder.allCases) { order in
                                Button {
                                    if sortOrder != order {
                                        sortOrderRaw = order.rawValue
                                        sortDirectionRaw = order.defaultDirection.rawValue
                                    }
                                } label: {
                                    HStack {
                                        Text(settings.localized("manuscripts.sort.\(order.rawValue)"))
                                        if sortOrder == order {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }

                        Section(settings.localized("manuscripts.sort.section.direction")) {
                            let directions: [PoemSortDirection] = sortOrder == .title
                                ? [.ascending, .descending]
                                : [.descending, .ascending]
                            ForEach(directions) { direction in
                                Button {
                                    sortDirectionRaw = direction.rawValue
                                } label: {
                                    HStack {
                                        Text(sortDirectionLabel(for: direction))
                                        if sortDirection == direction {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 14))
                            .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(settings.localized("manuscripts.sort"))
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)

                FolioHairline()

                if filteredPoems.isEmpty {
                    FolioEmptyStateView(
                        systemImage: "pencil.line",
                        title: settings.localized(poems.isEmpty ? "manuscripts.empty.title" : "manuscripts.empty.filtered.title"),
                        subtitle: settings.localized(poems.isEmpty ? "manuscripts.empty.subtitle" : "manuscripts.empty.filtered.subtitle"),
                        actionTitle: poems.isEmpty ? settings.localized("manuscripts.new") : nil,
                        action: poems.isEmpty ? createAndOpenPoem : nil
                    )
                } else {
                    List {
                        ForEach(filteredPoems) { poem in
                            Button {
                                isSearchFocused = false
                                if isSelecting {
                                    toggleSelection(poem.id)
                                } else if horizontalSizeClass == .regular {
                                    splitIsNewDraft = false
                                    selectedSplitPoem = poem
                                } else {
                                    navigationPath.append(.editor(poem, isNew: false))
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    if isSelecting {
                                        if let order = selectedPoemIDs.firstIndex(of: poem.id).map({ $0 + 1 }) {
                                            Text("\(order)")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.white)
                                                .frame(width: 22, height: 22)
                                                .background(FolioColors.accent(colorScheme))
                                                .clipShape(Circle())
                                        } else {
                                            Image(systemName: "circle")
                                                .foregroundStyle(FolioColors.inkTertiary(colorScheme))
                                                .font(.system(size: 20))
                                        }
                                    }
                                    poemRow(poem)
                                }
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(
                                (horizontalSizeClass == .regular && selectedSplitPoem?.id == poem.id)
                                ? FolioColors.surface(colorScheme)
                                : FolioColors.paper(colorScheme)
                            )
                            .listRowSeparatorTint(FolioColors.hairline(colorScheme))
                            .listRowInsets(EdgeInsets(top: 17, leading: 24, bottom: 17, trailing: 24))
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    poemToDelete = poem
                                } label: {
                                    Label(settings.localized("manuscripts.delete"), systemImage: "trash")
                                }
                                Button {
                                    poemToCollect = poem
                                } label: {
                                    Label(settings.localized("editor.menu.collect"), systemImage: "books.vertical")
                                }
                                .tint(FolioColors.accent(colorScheme))
                            }
                            .contextMenu {
                                Button {
                                    if horizontalSizeClass == .regular {
                                        splitIsNewDraft = false
                                        selectedSplitPoem = poem
                                    } else {
                                        navigationPath.append(.editor(poem, isNew: false))
                                    }
                                } label: {
                                    Label(settings.localized("bookshelf.edit"), systemImage: "pencil")
                                }
                                Button {
                                    poemToCollect = poem
                                } label: {
                                    Label(settings.localized("editor.menu.collect"), systemImage: "books.vertical")
                                }
                                Button(role: .destructive) {
                                    poemToDelete = poem
                                } label: {
                                    Label(settings.localized("manuscripts.delete"), systemImage: "trash")
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                }

                if isSelecting {
                    batchActionBar
                }
            }
        }
    }

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(settings.localized("manuscripts.title"))
                .font(.system(size: 32, weight: .bold))
                .tracking(-0.8)
                .foregroundStyle(FolioColors.inkPrimary(colorScheme))

            Spacer()

            if !poems.isEmpty {
                Button {
                    isSelecting.toggle()
                    if !isSelecting {
                        selectedPoemIDs.removeAll()
                    }
                } label: {
                    Text(settings.localized(isSelecting ? "editor.metadata.done" : "manuscripts.select"))
                        .font(.system(size: 15))
                        .foregroundStyle(FolioColors.accent(colorScheme))
                }
                .buttonStyle(.plain)
            }

            if !isSelecting {
                Button {
                    createAndOpenPoem()
                } label: {
                    Label(settings.localized("manuscripts.new"), systemImage: "plus")
                }
                .buttonStyle(FolioPrimaryButtonStyle())
            }
        }
    }

    private var batchActionBar: some View {
        VStack(spacing: 0) {
            FolioHairline()
            HStack(spacing: 16) {
                Button {
                    showBatchCollectSheet = true
                } label: {
                    Label(
                        settings.localizedFormat("manuscripts.batch_collect", selectedPoemIDs.count),
                        systemImage: "books.vertical"
                    )
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FolioColors.accent(colorScheme))
                }
                .disabled(selectedPoemIDs.isEmpty)

                Spacer()

                Button(role: .destructive) {
                    showBatchDeleteConfirm = true
                } label: {
                    Label(
                        settings.localizedFormat("manuscripts.batch_delete", selectedPoemIDs.count),
                        systemImage: "trash"
                    )
                    .font(.subheadline)
                }
                .disabled(selectedPoemIDs.isEmpty)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(FolioColors.paper(colorScheme))
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15))
                    .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                TextField("", text: $searchQuery)
                    .font(.system(size: 15))
                    .foregroundStyle(FolioColors.inkPrimary(colorScheme))
                    .focused($isSearchFocused)
                    .submitLabel(.search)
                    .onSubmit {
                        isSearchFocused = false
                    }
                    .accessibilityLabel(settings.localized("manuscripts.search.placeholder"))
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(FolioColors.inkTertiary(colorScheme))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 13)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 11)
                    .fill(FolioColors.searchBackground(colorScheme))
            )

            if isSearchFocused {
                Button(settings.localized("common.cancel")) {
                    isSearchFocused = false
                }
                .font(.system(size: 15))
                .foregroundStyle(FolioColors.accent(colorScheme))
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.18), value: isSearchFocused)
    }

    private func poemRow(_ poem: Poem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(poem.isUntitled ? settings.localized("manuscripts.untitled") : poem.title)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(FolioColors.inkPrimary(colorScheme))
                    .lineLimit(1)
                Spacer()
                Text(poem.createdAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.system(size: 13))
                    .foregroundStyle(FolioColors.inkSecondary(colorScheme))
            }

            let excerpt = poem.excerpt(maxLines: 1)
            Text(excerpt.isEmpty ? settings.localized("manuscripts.empty_body_snippet") : excerpt)
                .font(.system(size: 15))
                .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                .lineLimit(1)

            HStack(spacing: 7) {
                Circle()
                    .fill(FolioColors.statusDot(colorScheme))
                    .frame(width: 5, height: 5)
                if poem.collections.isEmpty {
                    Text(settings.localized("manuscripts.filter.uncollected"))
                        .font(.system(size: 13))
                        .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                } else {
                    Text(poem.collections.map {
                        "《\($0.title.isEmpty ? settings.localized("manuscripts.untitled") : $0.title)》"
                    }.joined(separator: "、"))
                        .font(.system(size: 13))
                        .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                        .lineLimit(1)
                }
            }
            .padding(.top, 2)
        }
        .contentShape(Rectangle())
    }

    private func sortDirectionLabel(for direction: PoemSortDirection) -> String {
        if sortOrder == .title {
            return settings.localized(
                direction == .ascending
                ? "manuscripts.sort.direction.title_ascending"
                : "manuscripts.sort.direction.title_descending"
            )
        }
        return settings.localized(
            direction == .descending
            ? "manuscripts.sort.direction.newest_first"
            : "manuscripts.sort.direction.oldest_first"
        )
    }

    private func toggleSelection(_ id: UUID) {
        if let idx = selectedPoemIDs.firstIndex(of: id) {
            selectedPoemIDs.remove(at: idx)
        } else {
            selectedPoemIDs.append(id)
        }
    }

    private func createAndOpenPoem() {
        isSearchFocused = false
        // Keep brand-new blank poem out of SwiftData until user enters content.
        let poem = Poem()
        if horizontalSizeClass == .regular {
            splitIsNewDraft = true
            selectedSplitPoem = poem
        } else {
            navigationPath.append(.editor(poem, isNew: true))
        }
    }
}

private struct BatchCollectPoemsSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \Collection.updatedAt, order: .reverse) private var collections: [Collection]
    @Query private var profiles: [AuthorProfile]

    let poems: [Poem]
    var onComplete: () -> Void
    @State private var newCollectionTitle: String = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) {
                        TextField(settings.localized("editor.collect.new_title"), text: $newCollectionTitle)
                        Button(settings.localized("editor.collect.create_and_add")) {
                            let trimmed = newCollectionTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            let col = CollectionService.createCollection(
                                title: trimmed,
                                authorName: profiles.first?.penName ?? "",
                                in: modelContext
                            )
                            CollectionService.addPoems(poems, to: col, in: modelContext)
                            dismiss()
                            onComplete()
                        }
                        .disabled(newCollectionTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section {
                    ForEach(collections) { collection in
                        Button {
                            CollectionService.addPoems(poems, to: collection, in: modelContext)
                            dismiss()
                            onComplete()
                        } label: {
                            HStack {
                                Text(collection.title.isEmpty ? settings.localized("manuscripts.untitled") : collection.title)
                                    .foregroundStyle(FolioColors.inkPrimary(colorScheme))
                                Spacer()
                                Text(settings.localizedFormat("bookshelf.item_count", collection.items.count))
                                    .font(.caption)
                                    .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle(settings.localized("editor.collect.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("manuscripts.cancel")) {
                        dismiss()
                    }
                }
            }
        }
    }
}
