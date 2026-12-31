import DesignSystem
import FolioCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

enum BatchImportEntryKind: Identifiable {
    case paste
    case file

    var id: Int { hashValue }
}

struct BatchPoemImportView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Poem.updatedAt, order: .reverse) private var existingPoems: [Poem]
    @Query(sort: \Collection.updatedAt, order: .reverse) private var collections: [Collection]

    let entryKind: BatchImportEntryKind

    @State private var rawText: String = ""
    @State private var sourceLabel: String = ""
    @State private var options = PoemImportOptions()
    @State private var isShowingFileImporter = false

    @State private var isParsing = false
    @State private var isCommitting = false
    @State private var hasParsed = false
    @State private var parseResult: PoemImportParseResult?
    @State private var candidates: [ImportedPoemCandidate] = []

    @State private var targetCollectionID: UUID?
    @State private var applyBatchDate: Bool = false
    @State private var batchWrittenAt: Date = Date()
    @State private var batchEpigraph: String = ""

    @State private var editingCandidate: ImportedPoemCandidate?
    @State private var committedBatch: PoemImportBatchRecord?
    @State private var errorMessage: String?
    @State private var undoMessage: String?

    private let batchStore = UserDefaultsImportBatchStore()

    private var selectedCount: Int {
        candidates.filter(\.isSelected).count
    }

    private var duplicateCount: Int {
        candidates.filter(\.isDuplicate).count
    }

    private var allowedContentTypes: [UTType] {
        var types: [UTType] = [.plainText]
        if let md = UTType(filenameExtension: "md") { types.append(md) }
        if let markdown = UTType(filenameExtension: "markdown") { types.append(markdown) }
        if let docx = UTType(filenameExtension: "docx") { types.append(docx) }
        return types
    }

    var body: some View {
        NavigationStack {
            Group {
                if let batch = committedBatch {
                    resultView(batch: batch)
                } else if hasParsed {
                    previewView
                } else {
                    inputView
                }
            }
            .navigationTitle(settings.localized("import.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(settings.localized("common.cancel")) {
                        dismiss()
                    }
                }
                if hasParsed && committedBatch == nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        EditButton()
                    }
                }
            }
            .fileImporter(
                isPresented: $isShowingFileImporter,
                allowedContentTypes: allowedContentTypes,
                allowsMultipleSelection: false
            ) { result in
                handleFileSelection(result)
            }
            .sheet(item: $editingCandidate) { candidate in
                CandidateEditorSheet(candidate: candidate) { updated in
                    if let idx = candidates.firstIndex(where: { $0.id == updated.id }) {
                        candidates[idx] = updated
                    }
                } onSplit: { left, right in
                    if let idx = candidates.firstIndex(where: { $0.id == left.id }) {
                        candidates[idx] = left
                        candidates.insert(right, at: idx + 1)
                        reindexCandidates()
                    }
                }
            }
            .onAppear {
                if entryKind == .file && rawText.isEmpty {
                    isShowingFileImporter = true
                }
                if sourceLabel.isEmpty {
                    sourceLabel = settings.localized("import.source.paste")
                }
            }
        }
    }

    // MARK: - Step 1: Input & Mode

    private var inputView: some View {
        Form {
            Section(settings.localized("import.section.mode")) {
                Picker(settings.localized("import.mode_label"), selection: $options.mode) {
                    ForEach(PoemImportMode.allCases) { mode in
                        Text(settings.localized("import.mode.\(mode.rawValue)")).tag(mode)
                    }
                }

                if options.mode == .auto || options.mode == .bookTitleMarks {
                    DisclosureGroup(settings.localized("import.bracket_toggles")) {
                        ForEach(TitleBracketStyle.allCases) { style in
                            Toggle(
                                style.displayLabel,
                                isOn: Binding(
                                    get: { options.enabledBracketStyles.contains(style) },
                                    set: { enabled in
                                        if enabled {
                                            options.enabledBracketStyles.insert(style)
                                        } else {
                                            options.enabledBracketStyles.remove(style)
                                        }
                                    }
                                )
                            )
                        }
                    }
                }

                if options.mode == .customDelimiter {
                    TextField(settings.localized("import.custom_separator"), text: $options.customSeparator)
                    TextField(settings.localized("import.custom_title_marker"), text: $options.customTitleMarker)
                    Toggle(settings.localized("import.first_line_title"), isOn: $options.treatFirstLineAsTitleWithSeparator)
                }
            }

            Section {
                Button {
                    isShowingFileImporter = true
                } label: {
                    Label(settings.localized("import.choose_file"), systemImage: "doc.text")
                }

                TextEditor(text: $rawText)
                    .frame(minHeight: 220)
                    .font(.system(.body, design: .serif))
            } header: {
                Text(settings.localized("import.section.text"))
            } footer: {
                Text(settings.localized("import.text_footer"))
            }

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    runParse()
                } label: {
                    HStack {
                        Spacer()
                        if isParsing {
                            ProgressView()
                        } else {
                            Text(settings.localized("import.parse_button"))
                                .fontWeight(.semibold)
                        }
                        Spacer()
                    }
                }
                .disabled(isParsing || rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    // MARK: - Step 2: Preview & Correction

    private var previewView: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    statBadge(title: settings.localized("import.stat.detected"), value: "\(candidates.count)")
                    statBadge(title: settings.localized("import.stat.selected"), value: "\(selectedCount)")
                    statBadge(title: settings.localized("import.stat.duplicates"), value: "\(duplicateCount)")
                }
                .padding(.vertical, 4)

                if let result = parseResult, result.hasAmbiguity {
                    Label(settings.localized("import.ambiguity_warning"), systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            Section(settings.localized("import.section.batch_options")) {
                Picker(settings.localized("import.target_collection"), selection: $targetCollectionID) {
                    Text(settings.localized("import.library_only")).tag(Optional<UUID>.none)
                    ForEach(collections) { col in
                        Text(col.title.isEmpty ? settings.localized("manuscripts.untitled") : col.title)
                            .tag(Optional(col.id))
                    }
                }

                Toggle(settings.localized("import.set_batch_date"), isOn: $applyBatchDate)
                if applyBatchDate {
                    DatePicker(settings.localized("editor.metadata.written_at"), selection: $batchWrittenAt, displayedComponents: .date)
                }

                TextField(settings.localized("import.batch_epigraph"), text: $batchEpigraph)
            }

            Section {
                ForEach($candidates) { $item in
                    HStack(alignment: .top, spacing: 12) {
                        Button {
                            item.isSelected.toggle()
                        } label: {
                            Image(systemName: item.isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 20))
                                .foregroundStyle(item.isSelected ? FolioColors.accent(colorScheme) : FolioColors.inkTertiary(colorScheme))
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? settings.localized("manuscripts.untitled") : item.title)
                                    .font(.headline)
                                    .foregroundStyle(FolioColors.inkPrimary(colorScheme))
                                Spacer()
                                if item.isDuplicate {
                                    Text(settings.localized("import.badge.duplicate"))
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.15))
                                        .clipShape(Capsule())
                                }
                                if item.isUnassignedLeadingText {
                                    Text(settings.localized("import.badge.unassigned"))
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(FolioColors.surface(colorScheme))
                                        .clipShape(Capsule())
                                }
                            }

                            Text(item.excerpt())
                                .font(.caption)
                                .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                                .lineLimit(2)

                            Text(settings.localizedFormat("editor.word_count", item.wordCount))
                                .font(.caption2)
                                .foregroundStyle(FolioColors.inkTertiary(colorScheme))
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            editingCandidate = item
                        }
                    }
                    .contextMenu {
                        Button {
                            editingCandidate = item
                        } label: {
                            Label(settings.localized("bookshelf.edit"), systemImage: "pencil")
                        }

                        if let idx = candidates.firstIndex(where: { $0.id == item.id }), idx + 1 < candidates.count {
                            Button {
                                mergeWithNext(at: idx)
                            } label: {
                                Label(settings.localized("import.action.merge_next"), systemImage: "arrow.triangle.merge")
                            }
                        }

                        if let idx = candidates.firstIndex(where: { $0.id == item.id }),
                           idx > 0,
                           !item.title.isEmpty {
                            Button {
                                PoemImportParser.demoteTitleToPreviousBody(at: idx, in: &candidates)
                            } label: {
                                Label(settings.localized("import.action.demote_title"), systemImage: "arrow.uturn.up")
                            }
                        }
                    }
                }
                .onMove { from, to in
                    candidates.move(fromOffsets: from, toOffset: to)
                    reindexCandidates()
                }
            } header: {
                Text(settings.localized("import.section.preview"))
            }

            if let errorMessage {
                Section {
                    Text(errorMessage).font(.footnote).foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    commitImport()
                } label: {
                    HStack {
                        Spacer()
                        if isCommitting {
                            ProgressView()
                        } else {
                            Text(settings.localizedFormat("import.confirm_count", selectedCount))
                                .fontWeight(.semibold)
                        }
                        Spacer()
                    }
                }
                .disabled(isCommitting || selectedCount == 0)

                Button(settings.localized("import.back_to_edit")) {
                    hasParsed = false
                }
            }
        }
    }

    // MARK: - Step 3: Result & Batch Undo

    private func resultView(batch: PoemImportBatchRecord) -> some View {
        Form {
            Section {
                VStack(alignment: .center, spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(FolioColors.accent(colorScheme))
                    Text(settings.localizedFormat("import.result_summary", batch.importedCount))
                        .font(.title3.weight(.semibold))
                    if batch.skippedDuplicateCount > 0 {
                        Text(settings.localizedFormat("import.result_skipped_dups", batch.skippedDuplicateCount))
                            .font(.footnote)
                            .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }

            if let undoMessage {
                Section {
                    Text(undoMessage).font(.footnote).foregroundStyle(FolioColors.inkSecondary(colorScheme))
                }
            }

            Section {
                Button(settings.localized("import.undo_batch"), role: .destructive) {
                    do {
                        let removed = try PoemImportService.undoBatch(batch, in: modelContext, batchStore: batchStore)
                        undoMessage = settings.localizedFormat("import.undo_done", removed)
                    } catch {
                        undoMessage = error.localizedDescription
                    }
                }

                Button(settings.localized("editor.metadata.done")) {
                    dismiss()
                }
            }
        }
    }

    private func statBadge(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline)
                .foregroundStyle(FolioColors.inkPrimary(colorScheme))
            Text(title)
                .font(.caption2)
                .foregroundStyle(FolioColors.inkSecondary(colorScheme))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Logic

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        errorMessage = nil
        switch result {
        case .failure(let err):
            errorMessage = err.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            let format = PoemImportFileFormat.detect(from: url)
            if format == .docx {
                errorMessage = PoemImportError.docxReserved.localizedDescription
                return
            }
            if format == .unknown {
                errorMessage = PoemImportError.unsupportedFileType(url.pathExtension).localizedDescription
                return
            }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                rawText = try PoemImportParser.decodeText(from: data)
                sourceLabel = url.lastPathComponent
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func runParse() {
        errorMessage = nil
        isParsing = true
        let textSnapshot = rawText
        let opts = options
        let existingSnapshot = existingPoems

        Task.detached(priority: .userInitiated) {
            let parsed = PoemImportParser.parse(textSnapshot, options: opts)
            let marked = PoemImportService.markDuplicates(in: parsed.candidates, existingPoems: existingSnapshot)
            await MainActor.run {
                parseResult = parsed
                candidates = marked
                isParsing = false
                hasParsed = true
            }
        }
    }

    private func mergeWithNext(at index: Int) {
        guard index + 1 < candidates.count else { return }
        var first = candidates[index]
        let second = candidates[index + 1]
        if first.body.isEmpty {
            first.body = second.body
        } else if !second.body.isEmpty {
            first.body += "\n\n" + second.body
        }
        candidates[index] = first
        candidates.remove(at: index + 1)
        reindexCandidates()
    }

    private func reindexCandidates() {
        for idx in candidates.indices {
            candidates[idx].orderIndex = idx
        }
    }

    private func commitImport() {
        errorMessage = nil
        isCommitting = true
        let targetCol = collections.first { $0.id == targetCollectionID }
        do {
            let batch = try PoemImportService.commitImport(
                candidates: candidates,
                sourceLabel: sourceLabel,
                targetCollection: targetCol,
                batchWrittenAt: applyBatchDate ? batchWrittenAt : nil,
                batchEpigraph: batchEpigraph.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : batchEpigraph,
                in: modelContext,
                batchStore: batchStore
            )
            isCommitting = false
            committedBatch = batch
        } catch {
            isCommitting = false
            errorMessage = error.localizedDescription
        }
    }
}

private struct CandidateEditorSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var bodyText: String
    @State private var splitMarker: String = "---"

    let original: ImportedPoemCandidate
    let onSave: (ImportedPoemCandidate) -> Void
    let onSplit: (ImportedPoemCandidate, ImportedPoemCandidate) -> Void

    init(
        candidate: ImportedPoemCandidate,
        onSave: @escaping (ImportedPoemCandidate) -> Void,
        onSplit: @escaping (ImportedPoemCandidate, ImportedPoemCandidate) -> Void
    ) {
        self.original = candidate
        _title = State(initialValue: candidate.title)
        _bodyText = State(initialValue: candidate.body)
        self.onSave = onSave
        self.onSplit = onSplit
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(settings.localized("editor.title.placeholder")) {
                    TextField(settings.localized("manuscripts.untitled"), text: $title)
                }

                Section(settings.localized("import.section.body")) {
                    TextEditor(text: $bodyText)
                        .frame(minHeight: 220)
                        .font(.system(.body, design: .serif))
                }

                Section {
                    TextField(settings.localized("import.split_marker"), text: $splitMarker)
                    Button(settings.localized("import.split_action")) {
                        if let range = bodyText.range(of: splitMarker) {
                            let leftBody = String(bodyText[..<range.lowerBound])
                            let rightBody = String(bodyText[range.upperBound...])
                            var left = original
                            left.title = title
                            left.body = leftBody
                            let right = ImportedPoemCandidate(
                                orderIndex: original.orderIndex + 1,
                                title: "",
                                body: rightBody,
                                isSelected: true
                            )
                            onSplit(left, right)
                            dismiss()
                        }
                    }
                    .disabled(splitMarker.isEmpty || !bodyText.contains(splitMarker))
                } header: {
                    Text(settings.localized("import.section.split"))
                } footer: {
                    Text(settings.localized("import.split_footer"))
                }
            }
            .navigationTitle(settings.localized("import.edit_candidate"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(settings.localized("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        var updated = original
                        updated.title = title
                        updated.body = bodyText
                        onSave(updated)
                        dismiss()
                    }
                }
            }
        }
    }
}
