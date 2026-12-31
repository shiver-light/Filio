import SwiftUI
import SwiftData
import FolioCore
import DesignSystem

private enum BookshelfDestination: Hashable {
    case reader(Collection)
    case detail(Collection, openSelectPoems: Bool)
}

struct BookshelfView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query(sort: \Collection.updatedAt, order: .reverse) private var collections: [Collection]

    @State private var ownership: CollectionOwnership = .mine
    @State private var sortOrder: CollectionSortOrder = .updatedAt
    @State private var navigationPath: [BookshelfDestination] = []
    @State private var showCreateSheet = false
    @State private var collectionToEdit: Collection?
    @State private var collectionToDelete: Collection?

    private var filteredCollections: [Collection] {
        let byOwner = collections.filter { $0.ownership == ownership }
        return CollectionService.sortCollections(byOwner, by: sortOrder)
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                FolioColors.paper(colorScheme)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    // Demo-style header: large title + right filled action pill
                    HStack(alignment: .center) {
                        Text(settings.localized("bookshelf.title"))
                            .font(.system(size: 32, weight: .bold))
                            .tracking(-0.8)
                            .foregroundStyle(FolioColors.inkPrimary(colorScheme))
                        Spacer()
                        if ownership == .mine {
                            Button {
                                showCreateSheet = true
                            } label: {
                                Label(settings.localized("bookshelf.new"), systemImage: "plus")
                            }
                            .buttonStyle(FolioPrimaryButtonStyle())
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .padding(.bottom, 12)

                    HStack(alignment: .center) {
                        FolioSegmentedBar(
                            items: CollectionOwnership.allCases,
                            selection: $ownership
                        ) { item in
                            settings.localized(item == .mine ? "bookshelf.segment.mine" : "bookshelf.segment.gifted")
                        }

                        Menu {
                            ForEach(CollectionSortOrder.allCases) { order in
                                Button {
                                    sortOrder = order
                                } label: {
                                    HStack {
                                        Text(settings.localized("bookshelf.sort.\(order.rawValue)"))
                                        if sortOrder == order {
                                            Image(systemName: "checkmark")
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

                    FolioHairline()

                    if ownership == .gifted && filteredCollections.isEmpty {
                        FolioEmptyStateView(
                            systemImage: "gift",
                            title: settings.localized("bookshelf.empty.gifted.title"),
                            subtitle: settings.localized("bookshelf.empty.gifted.subtitle")
                        )
                    } else {
                        ScrollView {
                            LazyVGrid(
                                columns: horizontalSizeClass == .regular
                                    ? [GridItem(.adaptive(minimum: 165, maximum: 210), spacing: 24)]
                                    : [GridItem(.flexible(), spacing: 20), GridItem(.flexible(), spacing: 20)],
                                spacing: 25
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
                                            navigationPath.append(.detail(collection, openSelectPoems: false))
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

                                        if sortOrder == .custom,
                                           let idx = filteredCollections.firstIndex(where: { $0.id == collection.id }) {
                                            if idx > 0 {
                                                Button {
                                                    CollectionService.moveCollections(
                                                        filteredCollections,
                                                        fromOffsets: IndexSet(integer: idx),
                                                        toOffset: idx - 1,
                                                        in: modelContext
                                                    )
                                                } label: {
                                                    Label(settings.localized("bookshelf.move_earlier"), systemImage: "arrow.left")
                                                }
                                            }
                                            if idx < filteredCollections.count - 1 {
                                                Button {
                                                    CollectionService.moveCollections(
                                                        filteredCollections,
                                                        fromOffsets: IndexSet(integer: idx),
                                                        toOffset: idx + 2,
                                                        in: modelContext
                                                    )
                                                } label: {
                                                    Label(settings.localized("bookshelf.move_later"), systemImage: "arrow.right")
                                                }
                                            }
                                        }

                                        Button(role: .destructive) {
                                            collectionToDelete = collection
                                        } label: {
                                            Label(settings.localized("bookshelf.delete"), systemImage: "trash")
                                        }
                                    }
                                }

                                if ownership == .mine {
                                    Button {
                                        showCreateSheet = true
                                    } label: {
                                        newBookDashedCard
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 22)

                            if ownership == .mine && filteredCollections.isEmpty {
                                Button {
                                    SampleLibrarySeeder.seedOriginalSampleCollection(in: modelContext)
                                } label: {
                                    Text(settings.localized("profile.seed_sample"))
                                }
                                .buttonStyle(FolioPrimaryButtonStyle(isSecondary: true))
                                .padding(.bottom, 24)
                            }
                        }
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: BookshelfDestination.self) { destination in
                switch destination {
                case .reader(let collection):
                    BookReaderView(collection: collection)
                case .detail(let collection, let openSelectPoems):
                    CollectionDetailView(collection: collection, initialOpenSelectPoems: openSelectPoems)
                }
            }
            .sheet(isPresented: $showCreateSheet) {
                CollectionMetadataSheet(collection: nil) { created in
                    navigationPath.append(.detail(created, openSelectPoems: true))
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

    private func bookCoverCard(for collection: Collection) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            BookCoverView(
                title: collection.title,
                subtitle: collection.subtitle,
                authorName: collection.authorName,
                coverStyle: collection.coverStyle,
                untitledLabel: settings.localized("manuscripts.untitled")
            )
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.25 : 0.08), radius: 6, x: 2, y: 4)

            VStack(alignment: .leading, spacing: 4) {
                Text(collection.title.isEmpty ? settings.localized("manuscripts.untitled") : collection.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(FolioColors.inkPrimary(colorScheme))
                    .lineLimit(1)

                Text(settings.localizedFormat("bookshelf.item_count", collection.items.count))
                    .font(.system(size: 13))
                    .foregroundStyle(FolioColors.inkSecondary(colorScheme))
            }
            .padding(.top, 9)
        }
    }

    private var newBookDashedCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(
                    Color(hex: "#C8BFB1"),
                    style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                )
                .aspectRatio(3.0 / 4.2, contentMode: .fit)
                .overlay {
                    VStack(spacing: 9) {
                        Image(systemName: "plus")
                            .font(.system(size: 24, weight: .light))
                        Text(settings.localized("bookshelf.new"))
                            .font(.system(size: 15))
                    }
                    .foregroundStyle(FolioColors.accent(colorScheme))
                }
            Spacer(minLength: 0)
        }
    }
}
