import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import FolioCore

private struct BackupJSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let fileData = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = fileData
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct BackupRestoreView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme

    @State private var backupDocument: BackupJSONDocument?
    @State private var showExporter = false
    @State private var showImporter = false

    @State private var pendingImportData: Data?
    @State private var pendingArchiveInfo: FolioBackupArchive?
    @State private var selectedRestoreMode: BackupRestoreMode = .merge
    @State private var showRestoreConfirm = false

    @State private var statusMessage: String?
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                Button {
                    exportBackup()
                } label: {
                    Label(settings.localized("backup.export"), systemImage: "arrow.up.doc")
                }
            } header: {
                Text(settings.localized("backup.section.export"))
            } footer: {
                Text(settings.localized("backup.export.footer"))
            }

            Section {
                Picker(settings.localized("backup.restore_mode"), selection: $selectedRestoreMode) {
                    Text(settings.localized("backup.mode.merge")).tag(BackupRestoreMode.merge)
                    Text(settings.localized("backup.mode.overwrite")).tag(BackupRestoreMode.overwrite)
                }

                Button {
                    errorMessage = nil
                    statusMessage = nil
                    showImporter = true
                } label: {
                    Label(settings.localized("backup.import"), systemImage: "arrow.down.doc")
                }
            } header: {
                Text(settings.localized("backup.section.import"))
            } footer: {
                Text(settings.localized(selectedRestoreMode == .merge ? "backup.mode.merge.desc" : "backup.mode.overwrite.desc"))
            }

            if let statusMessage {
                Section {
                    Text(statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(FolioTheme.accentLiterary(for: colorScheme))
                }
            }

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(settings.localized("profile.backup"))
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(
            isPresented: $showExporter,
            document: backupDocument,
            contentType: .json,
            defaultFilename: "Folio-Backup-\(Date().formatted(date: .numeric, time: .omitted))"
        ) { result in
            switch result {
            case .success:
                statusMessage = settings.localized("backup.export.success")
                errorMessage = nil
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handlePickedFile(result)
        }
        .alert(
            settings.localized("backup.confirm.title"),
            isPresented: $showRestoreConfirm
        ) {
            Button(
                settings.localized(selectedRestoreMode == .overwrite ? "backup.mode.overwrite" : "backup.mode.merge"),
                role: selectedRestoreMode == .overwrite ? .destructive : nil
            ) {
                performRestore()
            }
            Button(settings.localized("manuscripts.cancel"), role: .cancel) {
                pendingImportData = nil
                pendingArchiveInfo = nil
            }
        } message: {
            if let info = pendingArchiveInfo {
                Text(settings.localizedFormat(
                    "backup.confirm.message",
                    info.payload.poems.count,
                    info.payload.collections.count,
                    settings.localized(selectedRestoreMode == .overwrite ? "backup.mode.overwrite.short" : "backup.mode.merge.short")
                ))
            }
        }
    }

    private func exportBackup() {
        do {
            let data = try BackupService.exportBackupData(in: modelContext)
            backupDocument = BackupJSONDocument(data: data)
            let record = ExportRecord(
                kind: .backupJSON,
                title: settings.localized("profile.backup"),
                fileName: "Folio-Backup.json",
                fileSizeBytes: Int64(data.count)
            )
            modelContext.insert(record)
            try? modelContext.save()
            showExporter = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handlePickedFile(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            errorMessage = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            let didStart = url.startAccessingSecurityScopedResource()
            defer {
                if didStart { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let data = try Data(contentsOf: url)
                let archive = try BackupService.validateBackupData(data)
                pendingImportData = data
                pendingArchiveInfo = archive
                showRestoreConfirm = true
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func performRestore() {
        guard let data = pendingImportData else { return }
        do {
            let summary = try BackupService.restoreBackup(from: data, mode: selectedRestoreMode, in: modelContext)
            statusMessage = settings.localizedFormat(
                "backup.import.success",
                summary.poemsRestored,
                summary.collectionsRestored,
                summary.editionsRestored
            )
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        pendingImportData = nil
        pendingArchiveInfo = nil
    }
}
