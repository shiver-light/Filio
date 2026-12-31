import SwiftUI
import SwiftData
import FolioCore

private enum BookshelfDestination: Hashable {
    case reader(Collection)
    case detail(Collection)
}

struct BookshelfView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Query(sort: \Collection.updatedAt, order: .reverse) private var collections: [Collection]

    @State private var ownership: CollectionOwnership = .mine
    @State private var navigationPath: [BookshelfDestination] = []
    @State private var showCreateSheet = false
    @State private var collectionToEdit: Collection?
    @State private var collectionToDelete: Collection?

    private var filteredCollections: [Collection] {
        collections.filter { $0.ownership == ownership }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                FolioTheme.paperBackground(for: colorScheme)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    ownershipPicker
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 12)

                    Rectangle()
                        .fill(FolioTheme.hairline(for: colorScheme))
                        .frame(height: 0.5)

                    if filteredCollections.isEmpty {
                        emptyState
                    } else {
                        ScrollView {
                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: 20),
                                    GridItem(.flexible(), spacing: 20)
                                ],
                                spacing: 24
                            ) {
                                ForEach(filteredCollections) { collection in
                                    Button {
                                        navigationPath.append(.reader(collection))
                                    } label: {
                                        bookCoverCard(for: collection)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button {
                                            navigationPath.append(.reader(collection))
                                        } label: {
                                            Label(settings.localized("bookshelf.read"), systemImage: "book")
                                        }

                                        Button {
                                            navigationPath.append(.detail(collection))
                                        } label: {
                                            Label(settings.localized("bookshelf.arrange_and_design"), systemImage: "slider.horizontal.3")
                                        }

                                        Button {
                                            collectionToEdit = collection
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

                                        Button(role: .destructive) {
                                            collectionToDelete = collection
                                        } label: {
                                            Label(settings.localized("bookshelf.delete"), systemImage: "trash")
                                        }
                                    }
                                }
                            }
                            .padding(24)
                        }
                    }
                }
            }
            .navigationTitle(settings.localized("bookshelf.title"))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCreateSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 17, weight: .regular))
                    }
                    .accessibilityLabel(settings.localized("bookshelf.new"))
                }
            }
            .navigationDestination(for: BookshelfDestination.self) { destination in
                switch destination {
                case .reader(let collection):
                    BookReaderView(collection: collection)
                case .detail(let collection):
                    CollectionDetailView(collection: collection)
                }
            }
            .sheet(isPresented: $showCreateSheet) {
                CollectionMetadataSheet(collection: nil) { created in
                    navigationPath.append(.detail(created))
                }
            }
            .sheet(item: $collectionToEdit) { collection in
                CollectionMetadataSheet(collection: collection)
            }
            .alert(
                settings.localized("bookshelf.delete.confirm.title"),
                isPresented: Binding(
                    get: { collectionToDelete != nil },
                    set: { if !$0 { collectionToDelete = nil } }
                ),
                presenting: collectionToDelete
            ) { collection in
                Button(settings.localized("bookshelf.delete"), role: .destructive) {
                    CollectionService.deleteCollection(collection, in: modelContext)
                    collectionToDelete = nil
                }
                Button(settings.localized("manuscripts.cancel"), role: .cancel) {
                    collectionToDelete = nil
                }
            } message: { _ in
                Text(settings.localized("bookshelf.delete.confirm.message"))
            }
        }
    }

    private var ownershipPicker: some View {
        HStack(spacing: 24) {
            segmentButton(title: settings.localized("bookshelf.segment.mine"), target: .mine)
            segmentButton(title: settings.localized("bookshelf.segment.gifted"), target: .gifted)
            Spacer()
        }
    }

    private func segmentButton(title: String, target: CollectionOwnership) -> some View {
        let isSelected = ownership == target
        return Button {
            ownership = target
        } label: {
            VStack(spacing: 6) {
                Text(title)
                    .font(FolioTheme.font(.systemSans, size: 15, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? FolioTheme.inkPrimary(for: colorScheme) : FolioTheme.inkSecondary(for: colorScheme))
                Rectangle()
                    .fill(isSelected ? FolioTheme.accentLiterary(for: colorScheme) : .clear)
                    .frame(height: 1.5)
            }
        }
        .buttonStyle(.plain)
    }

    private func bookCoverCard(for collection: Collection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            BookCoverView(
                title: collection.title,
                subtitle: collection.subtitle,
                authorName: collection.authorName,
                coverStyle: collection.coverStyle,
                untitledLabel: settings.localized("manuscripts.untitled")
            )
            .overlay(
                RoundedRectangle(cornerRadius: 2)
                    .strokeBorder(FolioTheme.hairline(for: colorScheme), lineWidth: 0.75)
            )

            Text(settings.localizedFormat("bookshelf.item_count", collection.items.count))
                .font(.caption)
                .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "book.closed")
                .font(.system(size: 28, weight: .ultraLight))
                .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
            Text(settings.localized(ownership == .mine ? "bookshelf.empty.mine.title" : "bookshelf.empty.gifted.title"))
                .font(FolioTheme.font(.songti, size: 18))
                .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
            Text(settings.localized(ownership == .mine ? "bookshelf.empty.mine.subtitle" : "bookshelf.empty.gifted.subtitle"))
                .font(.subheadline)
                .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
        }
    }
}
