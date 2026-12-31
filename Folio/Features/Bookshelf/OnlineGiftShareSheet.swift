import CoreImage.CIFilterBuiltins
import DesignSystem
import FolioCore
import SwiftData
import SwiftUI

enum ShareExpiryOption: Int, CaseIterable, Identifiable {
    case oneDay = 1
    case sevenDays = 7
    case thirtyDays = 30
    case permanent = 0

    var id: Int { rawValue }

    @MainActor
    func title(settings: AppSettings) -> String {
        switch self {
        case .oneDay: return settings.localized("online_share.expiry.1d")
        case .sevenDays: return settings.localized("online_share.expiry.7d")
        case .thirtyDays: return settings.localized("online_share.expiry.30d")
        case .permanent: return settings.localized("online_share.expiry.permanent")
        }
    }
}

struct OnlineGiftShareSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let collection: Collection
    var preselectedEdition: Edition? = nil

    @State private var selectedEditionID: UUID?
    @State private var recipientName: String = ""
    @State private var dedicationMessage: String = ""
    @State private var usePasscode: Bool = false
    @State private var passcode: String = ""
    @State private var expiry: ShareExpiryOption = .sevenDays
    @State private var allowDownload: Bool = true
    @State private var showGiftCode: Bool = true

    @State private var isUploading: Bool = false
    @State private var uploadStatusText: String = ""
    @State private var errorMessage: String?
    @State private var uploadTask: Task<Void, Never>?
    @State private var createdShare: PublicationShareRecord?
    @State private var copiedLink: Bool = false

    private var sortedEditions: [Edition] {
        collection.editions.sorted { $0.finalizedAt > $1.finalizedAt }
    }

    private var selectedEdition: Edition? {
        if let id = selectedEditionID {
            return sortedEditions.first { $0.id == id }
        }
        return preselectedEdition ?? sortedEditions.first
    }

    var body: some View {
        NavigationStack {
            Form {
                if let share = createdShare, let url = shareURL(for: share) {
                    resultSection(share: share, url: url)
                } else {
                    editionSection
                    dedicationSection
                    accessSection
                    submitSection
                }
            }
            .navigationTitle(settings.localized("online_share.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(settings.localized("editor.metadata.done")) {
                        uploadTask?.cancel()
                        dismiss()
                    }
                }
            }
            .onAppear {
                if selectedEditionID == nil {
                    selectedEditionID = (preselectedEdition ?? sortedEditions.first)?.id
                }
            }
        }
    }

    // MARK: - Sections

    private var editionSection: some View {
        Section {
            if sortedEditions.isEmpty {
                Text(settings.localized("online_share.no_edition_hint"))
                    .font(.footnote)
                    .foregroundStyle(FolioColors.inkSecondary(colorScheme))
            } else {
                Picker(settings.localized("online_share.edition_picker"), selection: $selectedEditionID) {
                    ForEach(sortedEditions) { ed in
                        Text("\(ed.versionNumber) · \(ed.finalizedAt.formatted(date: .abbreviated, time: .omitted))")
                            .tag(Optional(ed.id))
                    }
                }
            }

            Button {
                let version = EditionService.suggestedNextVersion(for: collection)
                let newEd = EditionService.finalizeEdition(from: collection, versionNumber: version, in: modelContext)
                selectedEditionID = newEd.id
            } label: {
                Label(settings.localized("online_share.finalize_new"), systemImage: "checkmark.seal")
            }
        } header: {
            Text(settings.localized("online_share.section.edition"))
        }
    }

    private var dedicationSection: some View {
        Section(settings.localized("online_share.section.dedication")) {
            TextField(settings.localized("gift.recipient_placeholder"), text: $recipientName)
            TextField(settings.localized("gift.message_placeholder"), text: $dedicationMessage, axis: .vertical)
                .lineLimit(3...6)
            Toggle(settings.localized("gift.show_code"), isOn: $showGiftCode)
        }
    }

    private var accessSection: some View {
        Section {
            Toggle(settings.localized("online_share.use_passcode"), isOn: $usePasscode)
            if usePasscode {
                SecureField(settings.localized("online_share.passcode_placeholder"), text: $passcode)
            }

            Picker(settings.localized("online_share.expiry_label"), selection: $expiry) {
                ForEach(ShareExpiryOption.allCases) { opt in
                    Text(opt.title(settings: settings)).tag(opt)
                }
            }

            Toggle(settings.localized("online_share.allow_download"), isOn: $allowDownload)
        } header: {
            Text(settings.localized("online_share.section.access"))
        } footer: {
            Text(settings.localized("online_share.security_footer"))
        }
    }

    private var submitSection: some View {
        Section {
            if isUploading {
                HStack(spacing: 12) {
                    ProgressView()
                    Text(uploadStatusText)
                        .font(.subheadline)
                        .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                    Spacer()
                    Button(settings.localized("common.cancel"), role: .cancel) {
                        uploadTask?.cancel()
                        isUploading = false
                        uploadStatusText = ""
                    }
                }
            } else {
                Button {
                    startUpload()
                } label: {
                    HStack {
                        Spacer()
                        Text(settings.localized("online_share.create_link"))
                            .fontWeight(.semibold)
                        Spacer()
                    }
                }
                .disabled(selectedEdition == nil || (usePasscode && passcode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }

            if let errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                    Button(settings.localized("online_share.retry")) {
                        startUpload()
                    }
                    .font(.footnote)
                }
            }
        }
    }

    private func resultSection(share: PublicationShareRecord, url: URL) -> some View {
        Section {
            VStack(alignment: .center, spacing: 16) {
                if let qr = generateQRCode(from: url.absoluteString) {
                    Image(uiImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 170, height: 170)
                        .padding(12)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Text(url.absoluteString)
                    .font(.caption.monospaced())
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                    .foregroundStyle(FolioColors.inkSecondary(colorScheme))

                HStack(spacing: 12) {
                    Button {
                        UIPasteboard.general.string = url.absoluteString
                        copiedLink = true
                    } label: {
                        Label(
                            copiedLink ? settings.localized("online_share.copied") : settings.localized("online_share.copy_link"),
                            systemImage: copiedLink ? "checkmark" : "doc.on.doc"
                        )
                    }
                    .buttonStyle(.bordered)

                    ShareLink(item: url) {
                        Label(settings.localized("online_share.system_share"), systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.borderedProminent)
                }

                Button {
                    openURL(url)
                } label: {
                    Label(settings.localized("online_share.preview_web"), systemImage: "safari")
                }
                .font(.subheadline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        } header: {
            Text(settings.localized("online_share.result_header"))
        } footer: {
            Text(settings.localized("online_share.result_footer"))
        }
    }

    // MARK: - Actions

    private func shareURL(for record: PublicationShareRecord) -> URL? {
        if let web = record.webReaderUrl, let url = URL(string: web) {
            return url
        }
        return URL(string: "\(settings.serverBaseURLString)/s/\(record.shareId)")
    }

    private func startUpload() {
        guard let edition = selectedEdition else { return }
        errorMessage = nil
        isUploading = true
        uploadStatusText = settings.localized("online_share.status_packaging")

        let trimmedRecipient = recipientName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMessage = dedicationMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        let gift: GiftEdition? = (trimmedRecipient.isEmpty && trimmedMessage.isEmpty)
            ? nil
            : EditionService.createGiftEdition(
                for: edition,
                recipientName: trimmedRecipient,
                dedicationMessage: trimmedMessage,
                giftDate: Date(),
                showGiftCode: showGiftCode,
                in: modelContext
            )

        let service = settings.makePublicationService()
        let selectedUsePasscode = usePasscode
        let selectedPasscode = passcode
        let selectedExpiry = expiry.rawValue
        let selectedAllowDownload = allowDownload

        uploadTask = Task {
            do {
                try Task.checkCancellation()
                await MainActor.run {
                    uploadStatusText = settings.localized("online_share.status_uploading")
                }
                let publication = try await service.uploadEdition(edition, gift: nil)
                try Task.checkCancellation()

                await MainActor.run {
                    uploadStatusText = settings.localized("online_share.status_creating_share")
                }
                let options = ShareUploadOptions(
                    accessLevel: selectedUsePasscode ? .passcodeProtected : .publicLink,
                    passcode: selectedUsePasscode ? selectedPasscode : nil,
                    recipientName: trimmedRecipient.isEmpty ? nil : trimmedRecipient,
                    dedicationMessage: trimmedMessage.isEmpty ? nil : trimmedMessage
                )
                let record = try await service.createShare(
                    publicationId: publication.id,
                    options: options,
                    gift: gift,
                    expiresInDays: selectedExpiry == 0 ? 0 : selectedExpiry,
                    allowDownload: selectedAllowDownload
                )
                await MainActor.run {
                    isUploading = false
                    createdShare = record
                }
            } catch is CancellationError {
                await MainActor.run {
                    isUploading = false
                    uploadStatusText = ""
                }
            } catch {
                await MainActor.run {
                    isUploading = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func generateQRCode(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
