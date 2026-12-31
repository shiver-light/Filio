import SwiftUI
import SwiftData
import FolioCore

struct EditionListView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @Bindable var collection: Collection

    @State private var versionInput: String = ""
    @State private var selectedEditionForGift: Edition?
    @State private var selectedEditionForOnlineShare: Edition?
    @State private var selectedEditionForPDF: Edition?
    @State private var selectedEditionForReader: Edition?
    @State private var editionToDelete: Edition?
    @State private var draftCreatedAlert: Bool = false

    private var sortedEditions: [Edition] {
        collection.editions.sorted { $0.finalizedAt > $1.finalizedAt }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        TextField(settings.localized("edition.version_placeholder"), text: $versionInput)
                        Button(settings.localized("edition.finalize")) {
                            let created = EditionService.finalizeEdition(
                                from: collection,
                                versionNumber: versionInput,
                                in: modelContext
                            )
                            versionInput = EditionService.suggestedNextVersion(for: collection)
                            _ = created
                        }
                        .foregroundStyle(FolioTheme.accentLiterary(for: colorScheme))
                    }
                } header: {
                    Text(settings.localized("edition.section.finalize"))
                } footer: {
                    Text(settings.localized("edition.finalize_footer"))
                }

                Section(settings.localized("edition.section.history")) {
                    if sortedEditions.isEmpty {
                        Text(settings.localized("edition.empty"))
                            .font(.subheadline)
                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                    } else {
                        ForEach(sortedEditions) { edition in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(edition.versionNumber)
                                        .font(FolioTheme.font(.songti, size: 17, weight: .medium))
                                        .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                                    Spacer()
                                    Text(edition.finalizedAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption2)
                                        .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                                }

                                Text(settings.localizedFormat("edition.poem_count", EditionService.poemCount(in: edition)))
                                    .font(.caption)
                                    .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))

                                HStack(spacing: 14) {
                                    Button(settings.localized("edition.action.read")) {
                                        selectedEditionForReader = edition
                                    }
                                    Button(settings.localized("edition.action.export_pdf")) {
                                        selectedEditionForPDF = edition
                                    }
                                    Button(settings.localized("edition.action.gift")) {
                                        selectedEditionForGift = edition
                                    }
                                    Button(settings.localized("edition.action.online_share")) {
                                        selectedEditionForOnlineShare = edition
                                    }
                                    Spacer()
                                }
                                .font(.caption)
                                .foregroundStyle(FolioTheme.accentLiterary(for: colorScheme))
                                .padding(.top, 2)
                            }
                            .padding(.vertical, 4)
                            .contextMenu {
                                Button {
                                    EditionService.createDraft(
                                        from: edition,
                                        draftSuffix: settings.localized("edition.draft_suffix"),
                                        in: modelContext
                                    )
                                    draftCreatedAlert = true
                                } label: {
                                    Label(settings.localized("edition.action.create_draft"), systemImage: "doc.on.doc")
                                }

                                Button(role: .destructive) {
                                    editionToDelete = edition
                                } label: {
                                    Label(settings.localized("edition.action.delete"), systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(settings.localized("edition.list.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        dismiss()
                    }
                }
            }
            .onAppear {
                versionInput = EditionService.suggestedNextVersion(for: collection)
            }
            .sheet(item: $selectedEditionForPDF) { edition in
                PDFExportSheet(
                    input: PaginationBookInput(edition: edition),
                    defaultFileName: "\(edition.collectionTitle.isEmpty ? "Folio" : edition.collectionTitle)-\(edition.versionNumber)",
                    recordKind: .pdfCollection
                )
            }
            .sheet(item: $selectedEditionForGift) { edition in
                GiftEditionSheet(edition: edition)
            }
            .sheet(item: $selectedEditionForOnlineShare) { edition in
                OnlineGiftShareSheet(collection: collection, preselectedEdition: edition)
            }
            .fullScreenCover(item: $selectedEditionForReader) { edition in
                NavigationStack {
                    BookReaderView(edition: edition)
                }
            }
            .alert(settings.localized("edition.draft_created.title"), isPresented: $draftCreatedAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(settings.localized("edition.draft_created.message"))
            }
            .alert(
                settings.localized("edition.action.delete"),
                isPresented: Binding(
                    get: { editionToDelete != nil },
                    set: { if !$0 { editionToDelete = nil } }
                ),
                presenting: editionToDelete
            ) { edition in
                Button(settings.localized("edition.action.delete"), role: .destructive) {
                    EditionService.deleteEdition(edition, in: modelContext)
                    editionToDelete = nil
                }
                Button(settings.localized("manuscripts.cancel"), role: .cancel) {
                    editionToDelete = nil
                }
            } message: { _ in
                Text(settings.localized("edition.delete.confirm"))
            }
        }
    }
}

// MARK: - Gift Edition Sheet

struct GiftEditionSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let edition: Edition

    @State private var recipientName: String = ""
    @State private var dedicationMessage: String = ""
    @State private var giftDate: Date = Date()
    @State private var showGiftCode: Bool = true
    @State private var giftToExportPDF: GiftEdition?
    @State private var giftToExportEPUB: GiftEdition?
    @State private var giftToRead: GiftEdition?

    private var sortedGifts: [GiftEdition] {
        edition.giftEditions.sorted { $0.createdAt > $1.createdAt }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(settings.localized("gift.section.new")) {
                    TextField(settings.localized("gift.recipient"), text: $recipientName, prompt: Text(settings.localized("gift.recipient.placeholder")))
                    TextField(settings.localized("gift.message"), text: $dedicationMessage, prompt: Text(settings.localized("gift.message.placeholder")), axis: .vertical)
                        .lineLimit(3...6)
                    DatePicker(settings.localized("gift.date"), selection: $giftDate, displayedComponents: [.date])
                    Toggle(settings.localized("gift.show_code"), isOn: $showGiftCode)

                    Button {
                        let created = EditionService.createGiftEdition(
                            for: edition,
                            recipientName: recipientName,
                            dedicationMessage: dedicationMessage,
                            giftDate: giftDate,
                            showGiftCode: showGiftCode,
                            in: modelContext
                        )
                        recipientName = ""
                        dedicationMessage = ""
                        giftToExportPDF = created
                    } label: {
                        Label(settings.localized("gift.create_and_export"), systemImage: "gift")
                    }
                }

                Section(settings.localized("gift.section.history")) {
                    if sortedGifts.isEmpty {
                        Text(settings.localized("gift.empty"))
                            .font(.subheadline)
                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                    } else {
                        ForEach(sortedGifts) { gift in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(gift.recipientName.isEmpty ? settings.localized("gift.anonymous_recipient") : gift.recipientName)
                                        .font(.subheadline.weight(.medium))
                                    Spacer()
                                    Text(gift.giftCode)
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                                }
                                if !gift.dedicationMessage.isEmpty {
                                    Text(gift.dedicationMessage)
                                        .font(.caption)
                                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                                        .lineLimit(2)
                                }
                                HStack(spacing: 16) {
                                    Button(settings.localized("edition.action.read")) {
                                        giftToRead = gift
                                    }
                                    Button(settings.localized("edition.action.export_pdf")) {
                                        giftToExportPDF = gift
                                    }
                                    Button(settings.localized("share.export_epub")) {
                                        giftToExportEPUB = gift
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(FolioTheme.accentLiterary(for: colorScheme))
                                .padding(.top, 2)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle(settings.localized("gift.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        dismiss()
                    }
                }
            }
            .sheet(item: $giftToExportPDF) { gift in
                PDFExportSheet(
                    input: PaginationBookInput(
                        edition: edition,
                        giftEdition: gift,
                        giftTitleLabel: settings.localized("gift.dedication_page_title")
                    ),
                    defaultFileName: "\(edition.collectionTitle.isEmpty ? "Folio" : edition.collectionTitle)-\(gift.giftCode)",
                    recordKind: .giftPDF
                )
            }
            .sheet(item: $giftToExportEPUB) { gift in
                EPUBExportSheet(
                    input: PaginationBookInput(
                        edition: edition,
                        giftEdition: gift,
                        giftTitleLabel: settings.localized("gift.dedication_page_title")
                    ),
                    defaultFileName: "\(edition.collectionTitle.isEmpty ? "Folio" : edition.collectionTitle)-\(gift.giftCode)"
                )
            }
            .fullScreenCover(item: $giftToRead) { gift in
                NavigationStack {
                    BookReaderView(edition: edition, giftEdition: gift)
                }
            }
        }
    }
}
