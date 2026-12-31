import DesignSystem
import FolioCore
import SwiftUI

struct OnlineSharesManagementView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL

    @State private var shares: [PublicationShareRecord] = []
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?

    @State private var editingShare: PublicationShareRecord?
    @State private var editUsePasscode: Bool = false
    @State private var editPasscode: String = ""
    @State private var editExpiry: ShareExpiryOption = .sevenDays
    @State private var editAllowDownload: Bool = true

    @State private var shareToRevoke: PublicationShareRecord?
    @State private var publicationToDelete: UUID?

    @State private var credentialBackupText: String = ""
    @State private var showCredentialSheet: Bool = false
    @State private var credentialImportText: String = ""
    @State private var credentialNotice: String?

    private let credentialStore = KeychainInstallationCredentialStore()

    var body: some View {
        List {
            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section {
                if isLoading && shares.isEmpty {
                    ProgressView()
                } else if shares.isEmpty {
                    Text(settings.localized("online_manage.empty"))
                        .font(.subheadline)
                        .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                } else {
                    ForEach(shares) { share in
                        shareRow(share)
                    }
                }
            } header: {
                Text(settings.localized("online_manage.section.shares"))
            } footer: {
                Text(settings.localized("online_manage.revoke_notice"))
            }

            Section {
                Button(settings.localized("online_manage.credential_backup")) {
                    credentialBackupText = (try? credentialStore.exportJSONString()) ?? ""
                    showCredentialSheet = true
                }
            } header: {
                Text(settings.localized("online_manage.section.credential"))
            } footer: {
                Text(settings.localized("online_manage.credential_warning"))
            }
        }
        .navigationTitle(settings.localized("online_manage.title"))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await loadShares()
        }
        .task {
            await loadShares()
        }
        .sheet(item: $editingShare) { share in
            editAccessSheet(for: share)
        }
        .sheet(isPresented: $showCredentialSheet) {
            credentialSheet
        }
        .alert(settings.localized("online_manage.revoke_confirm_title"), isPresented: Binding(
            get: { shareToRevoke != nil },
            set: { if !$0 { shareToRevoke = nil } }
        )) {
            Button(settings.localized("common.cancel"), role: .cancel) { shareToRevoke = nil }
            Button(settings.localized("online_manage.action.revoke"), role: .destructive) {
                if let target = shareToRevoke {
                    Task { await revoke(target) }
                }
            }
        } message: {
            Text(settings.localized("online_manage.revoke_notice"))
        }
        .alert(settings.localized("online_manage.delete_pub_title"), isPresented: Binding(
            get: { publicationToDelete != nil },
            set: { if !$0 { publicationToDelete = nil } }
        )) {
            Button(settings.localized("common.cancel"), role: .cancel) { publicationToDelete = nil }
            Button(settings.localized("bookshelf.delete"), role: .destructive) {
                if let pubID = publicationToDelete {
                    Task { await deletePublication(pubID) }
                }
            }
        } message: {
            Text(settings.localized("online_manage.delete_pub_message"))
        }
    }

    private func shareRow(_ share: PublicationShareRecord) -> some View {
        let linkURL = URL(string: share.webReaderUrl ?? "\(settings.serverBaseURLString)/s/\(share.shareId)")
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(share.publicationTitle ?? "Folio")
                    .font(.headline)
                    .foregroundStyle(FolioColors.inkPrimary(colorScheme))
                Spacer()
                Text(statusBadge(share))
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(FolioColors.surface(colorScheme))
                    .clipShape(Capsule())
            }

            HStack(spacing: 8) {
                if let ver = share.publicationVersion, !ver.isEmpty {
                    Text(ver)
                }
                if let recipient = share.recipientName, !recipient.isEmpty {
                    Text("· \(recipient)")
                }
                Text("· \(share.createdAt.formatted(date: .abbreviated, time: .omitted))")
            }
            .font(.caption)
            .foregroundStyle(FolioColors.inkSecondary(colorScheme))

            if let expiresAt = share.expiresAt {
                Text(settings.localizedFormat("online_manage.expires_at", expiresAt.formatted(date: .abbreviated, time: .shortened)))
                    .font(.caption2)
                    .foregroundStyle(FolioColors.inkTertiary(colorScheme))
            }

            HStack(spacing: 12) {
                if let linkURL, !share.isRevoked {
                    Button(settings.localized("online_share.copy_link")) {
                        UIPasteboard.general.string = linkURL.absoluteString
                    }
                    ShareLink(item: linkURL) {
                        Text(settings.localized("online_share.system_share"))
                    }
                    Button(settings.localized("online_manage.action.edit")) {
                        editUsePasscode = share.requiresPasscode
                        editPasscode = ""
                        editAllowDownload = share.allowDownload ?? true
                        editExpiry = .sevenDays
                        editingShare = share
                    }
                    Button(settings.localized("online_manage.action.revoke"), role: .destructive) {
                        shareToRevoke = share
                    }
                }
                Spacer()
                Button(settings.localized("online_manage.action.delete_pub"), role: .destructive) {
                    publicationToDelete = share.publicationId
                }
            }
            .font(.caption)
            .padding(.top, 4)
        }
        .padding(.vertical, 4)
    }

    private func statusBadge(_ share: PublicationShareRecord) -> String {
        if share.isRevoked { return settings.localized("online_manage.status.revoked") }
        if share.isExpired == true { return settings.localized("online_manage.status.expired") }
        if share.requiresPasscode { return settings.localized("online_manage.status.passcode") }
        return settings.localized("online_manage.status.active")
    }

    private func editAccessSheet(for share: PublicationShareRecord) -> some View {
        NavigationStack {
            Form {
                Toggle(settings.localized("online_share.use_passcode"), isOn: $editUsePasscode)
                if editUsePasscode {
                    SecureField(settings.localized("online_share.passcode_placeholder"), text: $editPasscode)
                }
                Picker(settings.localized("online_share.expiry_label"), selection: $editExpiry) {
                    ForEach(ShareExpiryOption.allCases) { opt in
                        Text(opt.title(settings: settings)).tag(opt)
                    }
                }
                Toggle(settings.localized("online_share.allow_download"), isOn: $editAllowDownload)
            }
            .navigationTitle(settings.localized("online_manage.action.edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(settings.localized("common.cancel")) { editingShare = nil }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        Task { await saveEdit(share) }
                    }
                    .disabled(editUsePasscode && editPasscode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var credentialSheet: some View {
        NavigationStack {
            Form {
                Section(settings.localized("online_manage.credential_export")) {
                    if credentialBackupText.isEmpty {
                        Text(settings.localized("online_manage.credential_none"))
                            .font(.footnote)
                            .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                    } else {
                        Text(credentialBackupText)
                            .font(.caption2.monospaced())
                            .textSelection(.enabled)
                        Button(settings.localized("online_share.copy_link")) {
                            UIPasteboard.general.string = credentialBackupText
                            credentialNotice = settings.localized("online_share.copied")
                        }
                    }
                }

                Section(settings.localized("online_manage.credential_import")) {
                    TextField("JSON", text: $credentialImportText, axis: .vertical)
                        .lineLimit(3...6)
                        .font(.caption.monospaced())
                    Button(settings.localized("online_manage.credential_restore_btn")) {
                        do {
                            _ = try credentialStore.importJSONString(credentialImportText)
                            credentialNotice = settings.localized("online_manage.credential_restored")
                            Task { await loadShares() }
                        } catch {
                            credentialNotice = error.localizedDescription
                        }
                    }
                    .disabled(credentialImportText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if let credentialNotice {
                    Text(credentialNotice).font(.footnote)
                }
            }
            .navigationTitle(settings.localized("online_manage.credential_backup"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) { showCredentialSheet = false }
                }
            }
        }
    }

    private func loadShares() async {
        isLoading = true
        errorMessage = nil
        do {
            let list = try await settings.makePublicationService().listShares()
            shares = list
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func saveEdit(_ share: PublicationShareRecord) async {
        do {
            let opts = ShareUploadOptions(
                accessLevel: editUsePasscode ? .passcodeProtected : .publicLink,
                passcode: editUsePasscode ? editPasscode : nil
            )
            _ = try await settings.makePublicationService().updateShareAccess(
                shareId: share.shareId,
                options: opts,
                expiresInDays: editExpiry.rawValue,
                allowDownload: editAllowDownload
            )
            editingShare = nil
            await loadShares()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func revoke(_ share: PublicationShareRecord) async {
        do {
            try await settings.makePublicationService().revokeShare(shareId: share.shareId)
            shareToRevoke = nil
            await loadShares()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deletePublication(_ pubID: UUID) async {
        do {
            try await settings.makePublicationService().deletePublication(id: pubID)
            publicationToDelete = nil
            await loadShares()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
