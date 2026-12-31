import SwiftUI
import FolioCore
import DesignSystem

struct CollectionShareSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let collection: Collection

    @State private var showPDFExport = false
    @State private var showEPUBExport = false
    @State private var showEditionsAndGift = false
    @State private var showOnlineShare = false
    @State private var showOnlineManage = false
    @State private var selectedPoemForCard: Poem?

    private var poemsInCollection: [Poem] {
        collection.sortedItems.compactMap { $0.kind == .poem ? $0.poem : nil }
    }

    var body: some View {
        NavigationStack {
            List {
                Section(settings.localized("share.section.book")) {
                    Button {
                        showOnlineShare = true
                    } label: {
                        Label(settings.localized("share.online_gift_link"), systemImage: "link")
                    }

                    Button {
                        showOnlineManage = true
                    } label: {
                        Label(settings.localized("online_manage.title"), systemImage: "slider.horizontal.3")
                    }

                    Button {
                        showPDFExport = true
                    } label: {
                        Label(settings.localized("share.export_pdf"), systemImage: "doc.richtext")
                    }

                    Button {
                        showEPUBExport = true
                    } label: {
                        Label(settings.localized("share.export_epub"), systemImage: "book.closed")
                    }

                    Button {
                        showEditionsAndGift = true
                    } label: {
                        Label(settings.localized("share.gift_someone"), systemImage: "gift")
                    }
                }

                if !poemsInCollection.isEmpty {
                    Section(settings.localized("share.section.single_poem")) {
                        ForEach(poemsInCollection) { poem in
                            Button {
                                selectedPoemForCard = poem
                            } label: {
                                HStack {
                                    Text(poem.isUntitled ? settings.localized("manuscripts.untitled") : poem.title)
                                        .foregroundStyle(FolioColors.inkPrimary(colorScheme))
                                    Spacer()
                                    Image(systemName: "photo")
                                        .foregroundStyle(FolioColors.inkTertiary(colorScheme))
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(settings.localized("share.sheet.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showPDFExport) {
                PDFExportSheet(
                    input: PaginationBookInput(
                        collection: collection,
                        untitledLabel: settings.localized("manuscripts.untitled")
                    ),
                    defaultFileName: collection.title.isEmpty ? "Folio" : collection.title,
                    recordKind: .pdfCollection
                )
            }
            .sheet(isPresented: $showEPUBExport) {
                EPUBExportSheet(
                    input: PaginationBookInput(
                        collection: collection,
                        untitledLabel: settings.localized("manuscripts.untitled")
                    ),
                    defaultFileName: collection.title.isEmpty ? "Folio" : collection.title
                )
            }
            .sheet(isPresented: $showEditionsAndGift) {
                EditionListView(collection: collection)
            }
            .sheet(isPresented: $showOnlineShare) {
                OnlineGiftShareSheet(collection: collection)
            }
            .sheet(isPresented: $showOnlineManage) {
                NavigationStack {
                    OnlineSharesManagementView()
                }
            }
            .sheet(item: $selectedPoemForCard) { poem in
                PoemImageShareSheet(poem: poem)
            }
        }
        .presentationDetents([.medium, .large])
    }
}
