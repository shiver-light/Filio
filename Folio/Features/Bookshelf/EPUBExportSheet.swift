import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import FolioCore
import DesignSystem

private struct ExportedEPUBDocument: FileDocument {
    static var readableContentTypes: [UTType] { [UTType(filenameExtension: "epub") ?? .data] }
    var url: URL

    init(url: URL) { self.url = url }
    init(configuration: ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(url: url, options: .immediate)
    }
}

struct EPUBExportSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let input: PaginationBookInput
    let defaultFileName: String

    @State private var isExporting = false
    @State private var progress: Double = 0
    @State private var exportTask: Task<Void, Never>?
    @State private var result: EPUBExportResult?
    @State private var errorMessage: String?
    @State private var showFileExporter = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if isExporting {
                        VStack(alignment: .leading, spacing: 10) {
                            ProgressView(value: progress)
                            HStack {
                                Text(settings.localizedFormat("epub.exporting_progress", Int(progress * 100)))
                                    .font(.caption)
                                    .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                                Spacer()
                                Button(settings.localized("manuscripts.cancel"), role: .destructive) {
                                    exportTask?.cancel()
                                    isExporting = false
                                }
                                .font(.caption)
                            }
                        }
                        .padding(.vertical, 4)
                    } else {
                        Button {
                            startExport()
                        } label: {
                            Label(settings.localized("epub.generate"), systemImage: "book.closed")
                        }
                    }
                } footer: {
                    Text(settings.localized("epub.footer"))
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                if let result {
                    Section(settings.localized("pdf.section.ready")) {
                        HStack {
                            Text(settings.localized("pdf.file_size"))
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: result.fileSizeBytes, countStyle: .file))
                                .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                        }

                        ShareLink(item: result.fileURL) {
                            Label(settings.localized("pdf.share"), systemImage: "square.and.arrow.up")
                        }

                        Button {
                            showFileExporter = true
                        } label: {
                            Label(settings.localized("pdf.save_to_files"), systemImage: "folder")
                        }
                    }
                }
            }
            .navigationTitle(settings.localized("epub.export.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        exportTask?.cancel()
                        dismiss()
                    }
                }
            }
            .fileExporter(
                isPresented: $showFileExporter,
                document: result.map { ExportedEPUBDocument(url: $0.fileURL) },
                contentType: UTType(filenameExtension: "epub") ?? .data,
                defaultFilename: defaultFileName
            ) { _ in }
        }
    }

    private func startExport() {
        errorMessage = nil
        result = nil
        progress = 0
        isExporting = true

        let coverView = BookCoverView(
            title: input.title,
            subtitle: input.subtitle,
            authorName: input.authorName,
            coverStyle: input.coverStyle,
            untitledLabel: settings.localized("manuscripts.untitled")
        )
        let renderer = ImageRenderer(content: coverView.frame(width: 600, height: 840))
        renderer.scale = 2.0
        let coverPNG = renderer.uiImage?.pngData()

        let labels = PaginationLabels(
            untitled: settings.localized("manuscripts.untitled"),
            preface: settings.localized("node.kind.preface"),
            dedication: settings.localized("node.kind.dedication"),
            afterword: settings.localized("node.kind.afterword"),
            tableOfContents: settings.localized("toc.title"),
            chapterFormat: settings.localized("toc.chapter_prefix")
        )

        exportTask = Task { @MainActor in
            do {
                let exported = try await EPUBExportService.exportEPUB(
                    input: input,
                    fileName: defaultFileName,
                    labels: labels,
                    coverPNGData: coverPNG,
                    progress: { value in
                        self.progress = value
                    },
                    in: modelContext
                )
                self.result = exported
                self.isExporting = false
            } catch is CancellationError {
                self.isExporting = false
            } catch PDFExportError.cancelled {
                self.isExporting = false
            } catch {
                self.errorMessage = error.localizedDescription
                self.isExporting = false
            }
        }
    }
}
