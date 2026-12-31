import SwiftUI
import SwiftData
import UIKit
import FolioCore

/// Lightweight snapshot for deterministic Undo/Redo inside the plain-text poem editor.
private struct EditorSnapshot: Equatable {
    let title: String
    let body: String
}

private enum EditorField: Hashable {
    case title
    case body
}

struct PoemEditorView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    @Bindable var poem: Poem
    var isNewDraft: Bool = false

    @FocusState private var focusedField: EditorField?
    @State private var titleText: String = ""
    @State private var bodyText: String = ""
    @State private var isPreviewMode: Bool = false
    @State private var isSaving: Bool = false
    @State private var saveErrorMessage: String?
    @State private var hasLoaded: Bool = false
    @State private var hasEverSavedContent: Bool = false
    @State private var hasInsertedIntoContext: Bool = false

    @State private var undoStack: [EditorSnapshot] = []
    @State private var redoStack: [EditorSnapshot] = []
    @State private var isApplyingHistory: Bool = false
    @State private var saveTask: Task<Void, Never>?

    @State private var showMetadataSheet: Bool = false
    @State private var showRevisionsSheet: Bool = false
    @State private var showCollectSheet: Bool = false
    @State private var showImageShareSheet: Bool = false

    @State private var themeService = ThemeSelectionService()
    @State private var activePrompt: WritingTheme?
    @State private var hasResolvedPrompt: Bool = false

    var body: some View {
        ZStack {
            FolioTheme.paperBackground(for: colorScheme)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Spacer(minLength: 0)
                    Group {
                        if isPreviewMode {
                            previewArea
                        } else {
                            editorArea
                        }
                    }
                    .frame(maxWidth: 680)
                    Spacer(minLength: 0)
                }

                statusBar
            }
        }
        .navigationBarBackButtonHidden(false)
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(settings.localized("editor.metadata.done")) {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !isPreviewMode {
                    Button {
                        performUndo()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .disabled(undoStack.count <= 1)
                    .keyboardShortcut("z", modifiers: .command)
                    .accessibilityLabel(settings.localized("editor.undo"))

                    Button {
                        performRedo()
                    } label: {
                        Image(systemName: "arrow.uturn.forward")
                    }
                    .disabled(redoStack.isEmpty)
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .accessibilityLabel(settings.localized("editor.redo"))
                }

                Button {
                    if !isPreviewMode {
                        flushSaveAndRecordRevision()
                    }
                    isPreviewMode.toggle()
                } label: {
                    Text(settings.localized(isPreviewMode ? "editor.mode.write" : "editor.mode.preview"))
                        .font(.subheadline)
                }
                .keyboardShortcut("p", modifiers: .command)

                Menu {
                    Button {
                        pasteFromClipboard()
                    } label: {
                        Label(settings.localized("editor.menu.paste"), systemImage: "doc.on.clipboard")
                    }

                    Button {
                        showMetadataSheet = true
                    } label: {
                        Label(settings.localized("editor.menu.metadata"), systemImage: "info.circle")
                    }

                    Button {
                        flushSaveAndRecordRevision()
                        showRevisionsSheet = true
                    } label: {
                        Label(settings.localized("editor.menu.revisions"), systemImage: "clock.arrow.circlepath")
                    }

                    Button {
                        showCollectSheet = true
                    } label: {
                        Label(settings.localized("editor.menu.collect"), systemImage: "books.vertical")
                    }

                    Button {
                        flushSaveAndRecordRevision()
                        showImageShareSheet = true
                    } label: {
                        Label(settings.localized("poem_card.title"), systemImage: "photo")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .onAppear {
            loadFromModel()
            if isNewDraft && !hasEverSavedContent {
                if settings.promptCreationEnabled && !poem.hasThemePrompt && !hasResolvedPrompt {
                    if activePrompt == nil {
                        activePrompt = themeService.drawNext()
                    }
                } else {
                    hasResolvedPrompt = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                        focusedField = .body
                    }
                }
            } else {
                hasResolvedPrompt = true
            }
        }
        .onDisappear {
            saveTask?.cancel()
            let isCompletelyBlank =
                titleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                poem.epigraph.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                poem.location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                poem.revisions.isEmpty &&
                poem.collections.isEmpty
            // Only discard brand-new blank drafts; never auto-delete an existing poem when cleared.
            if isNewDraft && !hasEverSavedContent && isCompletelyBlank {
                if hasInsertedIntoContext {
                    PoemService.deletePoem(poem, in: modelContext)
                }
            } else {
                flushSaveAndRecordRevision()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background || newPhase == .inactive {
                flushSaveAndRecordRevision()
            }
        }
        .sheet(isPresented: $showMetadataSheet) {
            PoemMetadataSheet(poem: poem)
        }
        .sheet(isPresented: $showRevisionsSheet, onDismiss: {
            // Sync editor text in case a revision was restored.
            loadFromModel(resetHistory: true)
        }) {
            PoemRevisionsSheet(poem: poem)
        }
        .sheet(isPresented: $showCollectSheet) {
            CollectPoemSheet(poem: poem)
        }
        .sheet(isPresented: $showImageShareSheet) {
            PoemImageShareSheet(poem: poem)
        }
    }

    private func promptTitleSlot(prompt: WritingTheme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(settings.localized(prompt.category.localizationKey))
                .font(.caption)
                .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))

            Text(prompt.text)
                .font(FolioTheme.font(settings.defaultFontStyle, size: 22, weight: .medium))
                .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))

            HStack(spacing: 14) {
                Button {
                    confirmPrompt(prompt)
                } label: {
                    Text(settings.localized("theme.action.use_this"))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(FolioTheme.accentLiterary(for: colorScheme))
                }
                .buttonStyle(.plain)

                Button {
                    activePrompt = themeService.drawNext()
                } label: {
                    Label(settings.localized("theme.action.another"), systemImage: "arrow.clockwise")
                        .font(.subheadline)
                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                }
                .buttonStyle(.plain)

                Button {
                    activePrompt = nil
                    hasResolvedPrompt = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                        focusedField = .body
                    }
                } label: {
                    Text(settings.localized("theme.action.free_write"))
                        .font(.subheadline)
                        .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 2)
        }
    }

    private func confirmPrompt(_ prompt: WritingTheme) {
        poem.themeID = prompt.id
        poem.themeText = prompt.text
        poem.themeCategory = prompt.category.rawValue
        poem.themeSelectedAt = Date()
        themeService.markConfirmed(prompt)

        titleText = prompt.text
        hasResolvedPrompt = true
        activePrompt = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            focusedField = .body
        }
    }

    // MARK: - Write Mode (Minimalist Plain Text)

    private var editorArea: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isNewDraft && settings.promptCreationEnabled && !hasResolvedPrompt, let prompt = activePrompt {
                promptTitleSlot(prompt: prompt)
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                    .padding(.bottom, 12)
            } else {
                TextField(
                    "",
                    text: $titleText,
                    prompt: Text(settings.localized("editor.title.placeholder"))
                        .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme)),
                    axis: .vertical
                )
                .focused($focusedField, equals: .title)
                .font(FolioTheme.font(settings.defaultFontStyle, size: 22, weight: .medium))
                .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 10)
                .onChange(of: titleText) { _, _ in
                    handleTextChange()
                }
            }

            if !poem.epigraph.isEmpty || !poem.location.isEmpty {
                metadataSubtitle
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)
            }

            ZStack(alignment: .topLeading) {
                if bodyText.isEmpty {
                    Text(settings.localized("editor.body.placeholder"))
                        .font(FolioTheme.font(settings.defaultFontStyle, size: 17))
                        .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                        .padding(.horizontal, 29)
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $bodyText)
                    .focused($focusedField, equals: .body)
                    .font(FolioTheme.font(settings.defaultFontStyle, size: 17))
                    .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                    .lineSpacing(8)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 20)
                    .onChange(of: bodyText) { _, _ in
                        handleTextChange()
                    }
            }
        }
    }

    // MARK: - Preview Mode

    private var previewArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !poem.isUntitled {
                    Text(poem.title)
                        .font(FolioTheme.font(settings.defaultFontStyle, size: 24, weight: .medium))
                        .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                } else {
                    Text(settings.localized("manuscripts.untitled"))
                        .font(FolioTheme.font(settings.defaultFontStyle, size: 22))
                        .italic()
                        .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                }

                if !poem.epigraph.isEmpty {
                    Text(poem.epigraph)
                        .font(FolioTheme.font(settings.defaultFontStyle, size: 14))
                        .italic()
                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(FolioTheme.hairline(for: colorScheme))
                                .frame(width: 2)
                        }
                }

                // Preserve exact newlines, blank lines, spaces, and indentation.
                Text(bodyText)
                    .font(FolioTheme.font(settings.defaultFontStyle, size: 17))
                    .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                    .lineSpacing(9)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if !poem.location.isEmpty {
                    Text("\(poem.writtenAt.formatted(date: .long, time: .omitted)) · \(poem.location)")
                        .font(.caption)
                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                        .padding(.top, 12)
                } else {
                    Text(poem.writtenAt.formatted(date: .long, time: .omitted))
                        .font(.caption)
                        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                        .padding(.top, 12)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 32)
        }
    }

    private var metadataSubtitle: some View {
        HStack(spacing: 10) {
            if !poem.epigraph.isEmpty {
                Text(poem.epigraph)
                    .lineLimit(1)
            }
            if !poem.location.isEmpty {
                Text("· \(poem.location)")
            }
        }
        .font(.caption)
        .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
    }

    // MARK: - Bottom Status Bar

    private var statusBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(FolioTheme.hairline(for: colorScheme))
                .frame(height: 0.5)

            HStack(spacing: 12) {
                Text(settings.localizedFormat("editor.stats.chars", bodyText.filter { !$0.isNewline }.count))
                Text("·")
                Text(settings.localizedFormat("editor.stats.lines", bodyText.isEmpty ? 0 : bodyText.components(separatedBy: .newlines).count))
                Spacer()
                if saveErrorMessage != nil {
                    Button {
                        persistCurrentText()
                    } label: {
                        Text(settings.localized("editor.save_failed_retry"))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(isSaving ? settings.localized("editor.saving") : settings.localized("editor.saved"))
                        .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                }
            }
            .font(.caption2)
            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(FolioTheme.paperBackground(for: colorScheme))
        }
    }

    // MARK: - Persistence & Undo/Redo

    private func loadFromModel(resetHistory: Bool = false) {
        isApplyingHistory = true
        titleText = poem.title
        bodyText = poem.body
        if !hasLoaded {
            hasInsertedIntoContext = (poem.modelContext != nil)
            hasEverSavedContent = !poem.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                !poem.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                !poem.epigraph.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                !poem.location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                !poem.revisions.isEmpty ||
                !poem.collections.isEmpty
        }
        if !hasLoaded || resetHistory {
            let initial = EditorSnapshot(title: poem.title, body: poem.body)
            undoStack = [initial]
            redoStack = []
            hasLoaded = true
        }
        isApplyingHistory = false
    }

    private func handleTextChange() {
        guard hasLoaded, !isApplyingHistory else { return }

        let current = EditorSnapshot(title: titleText, body: bodyText)
        if undoStack.last != current {
            undoStack.append(current)
            if undoStack.count > 100 {
                undoStack.removeFirst()
            }
            redoStack.removeAll()
        }

        scheduleAutoSave()
    }

    private func scheduleAutoSave() {
        isSaving = true
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            persistCurrentText()
            PoemService.recordRevisionIfNeeded(
                for: poem,
                note: settings.localized("editor.revisions.note.auto"),
                minimumInterval: 45,
                in: modelContext
            )
            isSaving = false
        }
    }

    private func persistCurrentText() {
        // Never trim title or body; preserve all whitespace, blank lines, and indentation.
        let hasText = !titleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if isNewDraft && !hasEverSavedContent && !hasText {
            return
        }
        if hasText {
            hasEverSavedContent = true
            if !hasInsertedIntoContext && poem.modelContext == nil {
                modelContext.insert(poem)
                hasInsertedIntoContext = true
            }
        }
        if poem.title != titleText || poem.body != bodyText || saveErrorMessage != nil {
            poem.title = titleText
            poem.body = bodyText
            poem.updatedAt = Date()
            do {
                try modelContext.save()
                saveErrorMessage = nil
            } catch {
                saveErrorMessage = error.localizedDescription
            }
        }
    }

    private func pasteFromClipboard() {
        guard let pasted = UIPasteboard.general.string, !pasted.isEmpty else { return }
        if bodyText.isEmpty {
            bodyText = pasted
        } else if bodyText.hasSuffix("\n") {
            bodyText += pasted
        } else {
            bodyText += "\n" + pasted
        }
    }

    private func flushSaveAndRecordRevision() {
        saveTask?.cancel()
        persistCurrentText()
        PoemService.recordRevisionIfNeeded(
            for: poem,
            note: settings.localized("editor.revisions.note.auto"),
            minimumInterval: 30,
            in: modelContext
        )
        isSaving = false
    }

    private func performUndo() {
        guard undoStack.count > 1 else { return }
        let current = undoStack.removeLast()
        redoStack.append(current)
        if let previous = undoStack.last {
            isApplyingHistory = true
            titleText = previous.title
            bodyText = previous.body
            isApplyingHistory = false
            scheduleAutoSave()
        }
    }

    private func performRedo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(next)
        isApplyingHistory = true
        titleText = next.title
        bodyText = next.body
        isApplyingHistory = false
        scheduleAutoSave()
    }
}
