import SwiftUI
import SwiftData
import FolioCore

struct ManuscriptsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \Poem.updatedAt, order: .reverse) private var poems: [Poem]

    @State private var searchQuery: String = ""
    @State private var selectedFilter: PoemFilter = .all
    @State private var navigationPath: [Poem] = []
    @State private var poemToDelete: Poem?

    private var filteredPoems: [Poem] {
        PoemService.filterPoems(poems, filter: selectedFilter, query: searchQuery)
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                FolioTheme.paperBackground(for: colorScheme)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    searchBar
                        .padding(.horizontal, 20)
                        .padding(.top, 6)

                    filterBar
                        .padding(.horizontal, 20)
                        .padding(.top, 12)

                    Rectangle()
                        .fill(FolioTheme.hairline(for: colorScheme))
                        .frame(height: 0.5)

                    if filteredPoems.isEmpty {
                        emptyState
                    } else {
                        List {
                            ForEach(filteredPoems) { poem in
                                Button {
                                    navigationPath.append(poem)
                                } label: {
                                    poemRow(poem)
                                }
                                .buttonStyle(.plain)
                                .listRowBackground(FolioTheme.paperBackground(for: colorScheme))
                                .listRowSeparatorTint(FolioTheme.hairline(for: colorScheme))
                                .listRowInsets(EdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20))
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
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
                    }
                }
            }
            .navigationTitle(settings.localized("manuscripts.title"))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        createAndOpenPoem()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 17, weight: .regular))
                    }
                    .accessibilityLabel(settings.localized("manuscripts.new"))
                }
            }
            .navigationDestination(for: Poem.self) { poem in
                PoemEditorView(poem: poem)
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
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14))
                .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
            TextField(
                "",
                text: $searchQuery,
                prompt: Text(settings.localized("manuscripts.search.placeholder"))
                    .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
            )
            .font(.subheadline)
            .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(FolioTheme.surfaceSecondary(for: colorScheme))
        )
    }

    private var filterBar: some View {
        HStack(spacing: 24) {
            ForEach(PoemFilter.allCases) { filter in
                let isSelected = selectedFilter == filter
                Button {
                    selectedFilter = filter
                } label: {
                    VStack(spacing: 6) {
                        Text(settings.localized("manuscripts.filter.\(filter.rawValue)"))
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

    private func poemRow(_ poem: Poem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                if poem.isUntitled {
                    Text(settings.localized("manuscripts.untitled"))
                        .font(FolioTheme.font(settings.defaultFontStyle, size: 18))
                        .italic()
                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                } else {
                    Text(poem.title)
                        .font(FolioTheme.font(settings.defaultFontStyle, size: 18, weight: .medium))
                        .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                }
                Spacer()
                Text(poem.createdAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
            }

            let excerpt = poem.excerpt(maxLines: 2)
            if !excerpt.isEmpty {
                Text(excerpt)
                    .font(FolioTheme.font(settings.defaultFontStyle, size: 14))
                    .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                    .lineSpacing(4)
                    .lineLimit(2)
            }

            if !poem.collections.isEmpty {
                HStack(spacing: 6) {
                    ForEach(poem.collections.prefix(3)) { collection in
                        Text(collection.title.isEmpty ? settings.localized("manuscripts.untitled") : collection.title)
                            .font(.caption2)
                            .foregroundStyle(FolioTheme.accentLiterary(for: colorScheme))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .overlay(
                                RoundedRectangle(cornerRadius: 3)
                                    .strokeBorder(FolioTheme.accentLiterary(for: colorScheme).opacity(0.45), lineWidth: 0.6)
                            )
                    }
                }
                .padding(.top, 2)
            }
        }
        .contentShape(Rectangle())
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "pencil.line")
                .font(.system(size: 28, weight: .ultraLight))
                .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
            Text(settings.localized(poems.isEmpty ? "manuscripts.empty.title" : "manuscripts.empty.filtered.title"))
                .font(FolioTheme.font(.songti, size: 18))
                .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
            Text(settings.localized(poems.isEmpty ? "manuscripts.empty.subtitle" : "manuscripts.empty.filtered.subtitle"))
                .font(.subheadline)
                .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
        }
    }

    private func createAndOpenPoem() {
        let poem = Poem()
        modelContext.insert(poem)
        try? modelContext.save()
        navigationPath.append(poem)
    }
}
