import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import FolioCore

private struct ExportedPDFDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf] }
    var url: URL

    init(url: URL) {
        self.url = url
    }

    init(configuration: ReadConfiguration) throws {
        throw CocoaError(.fileReadUnsupportedScheme)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(url: url, options: .immediate)
    }
}

private enum PDFSizeChoice: String, CaseIterable, Identifiable {
    case bookDefault
    case a5
    case a4
    case custom
    var id: String { rawValue }
}

struct PDFExportSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let input: PaginationBookInput
    let defaultFileName: String
    let recordKind: ExportKind

    @State private var sizeChoice: PDFSizeChoice = .bookDefault
    @State private var customWidth: Double = 420
    @State private var customHeight: Double = 595

    @State private var isExporting: Bool = false
    @State private var progress: Double = 0
    @State private var exportTask: Task<Void, Never>?
    @State private var result: PDFExportResult?
    @State private var errorMessage: String?
    @State private var showFileExporter: Bool = false

    private var selectedPreset: PDFPageSizePreset {
        switch sizeChoice {
        case .bookDefault:
            let s = input.typesettingStyle.bookTrimSize.pointSize
            return .custom(width: s.width, height: s.height)
        case .a5: return .a5
        case .a4: return .a4
        case .custom: return .custom(width: customWidth, height: customHeight)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(settings.localized("pdf.section.size")) {
                    Picker(settings.localized("pdf.page_size"), selection: $sizeChoice) {
                        Text(settings.localized("pdf.size.book_default")).tag(PDFSizeChoice.bookDefault)
                        Text("A5").tag(PDFSizeChoice.a5)
                        Text("A4").tag(PDFSizeChoice.a4)
                        Text(settings.localized("pdf.size.custom")).tag(PDFSizeChoice.custom)
                    }
                    .pickerStyle(.segmented)

                    if sizeChoice == .custom {
                        Stepper(settings.localizedFormat("pdf.custom_width", Int(customWidth)), value: $customWidth, in: 300...800, step: 20)
                        Stepper(settings.localizedFormat("pdf.custom_height", Int(customHeight)), value: $customHeight, in: 400...1100, step: 20)
                    }
                }

                Section {
                    if isExporting {
                        VStack(alignment: .leading, spacing: 10) {
                            ProgressView(value: progress)
                            HStack {
                                Text(settings.localizedFormat("pdf.exporting_progress", Int(progress * 100)))
                                    .font(.caption)
                                    .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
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
                            Label(settings.localized("pdf.generate"), systemImage: "doc.richtext")
                        }
                    }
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
                            Text(settings.localized("pdf.page_count"))
                            Spacer()
                            Text("\(result.pageCount)")
                                .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                        }

                        HStack {
                            Text(settings.localized("pdf.file_size"))
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: result.fileSizeBytes, countStyle: .file))
                                .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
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
            .navigationTitle(settings.localized("pdf.export.title"))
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
                document: result.map { ExportedPDFDocument(url: $0.fileURL) },
                contentType: .pdf,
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
                let exported = try await PDFExportService.exportPDF(
                    input: input,
                    fileName: defaultFileName,
                    pageSizePreset: selectedPreset,
                    labels: labels,
                    coverImageProvider: { size in
                        let renderer = ImageRenderer(content: coverView.frame(width: size.width, height: size.height))
                        renderer.scale = 2.0
                        return renderer.cgImage
                    },
                    progress: { value in
                        self.progress = value
                    },
                    recordKind: recordKind,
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
