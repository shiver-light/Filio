import SwiftUI
import SwiftData
import FolioCore

// MARK: - Metadata Sheet (Epigraph, Location, Written Date, Timestamps)

struct PoemMetadataSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @Bindable var poem: Poem

    var body: some View {
        NavigationStack {
            Form {
                Section(settings.localized("editor.metadata.epigraph")) {
                    TextField(
                        "",
                        text: $poem.epigraph,
                        prompt: Text(settings.localized("editor.metadata.epigraph.placeholder")),
                        axis: .vertical
                    )
                    .lineLimit(2...4)
                }

                Section(settings.localized("editor.metadata.location")) {
                    TextField(
                        "",
                        text: $poem.location,
                        prompt: Text(settings.localized("editor.metadata.location.placeholder"))
                    )
                }

                Section(settings.localized("editor.metadata.written_at")) {
                    DatePicker(
                        settings.localized("editor.metadata.written_at"),
                        selection: $poem.writtenAt,
                        displayedComponents: [.date]
                    )
                }

                if poem.hasThemePrompt, let themeText = poem.themeText {
                    Section(settings.localized("theme.metadata.section")) {
                        HStack {
                            Text(themeText)
                                .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                            Spacer()
                            if let catRaw = poem.themeCategory, let cat = ThemeCategory(rawValue: catRaw) {
                                Text(settings.localized(cat.localizationKey))
                                    .font(.caption)
                                    .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                            }
                        }
                    }
                }

                Section {
                    HStack {
                        Text(settings.localizedFormat("editor.created_at", poem.createdAt.formatted(date: .abbreviated, time: .shortened)))
                        Spacer()
                    }
                    .font(.caption)
                    .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))

                    HStack {
                        Text(settings.localizedFormat("editor.updated_at", poem.updatedAt.formatted(date: .abbreviated, time: .shortened)))
                        Spacer()
                    }
                    .font(.caption)
                    .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                }
            }
            .navigationTitle(settings.localized("editor.metadata.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        poem.updatedAt = Date()
                        try? modelContext.save()
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Local Revision History Sheet

struct PoemRevisionsSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let poem: Poem
    @State private var revisionToRestore: PoemRevision?

    var body: some View {
        NavigationStack {
            Group {
                if poem.sortedRevisions.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "clock")
                            .font(.system(size: 26, weight: .ultraLight))
                            .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                        Text(settings.localized("editor.revisions.empty"))
                            .font(FolioTheme.font(.songti, size: 17))
                        Text(settings.localized("editor.revisions.empty.subtitle"))
                            .font(.caption)
                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 36)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(FolioTheme.paperBackground(for: colorScheme))
                } else {
                    List {
                        ForEach(poem.sortedRevisions) { revision in
                            NavigationLink {
                                PoemRevisionDetailView(poem: poem, revision: revision) {
                                    revisionToRestore = revision
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(revision.title.isEmpty ? settings.localized("manuscripts.untitled") : revision.title)
                                            .font(FolioTheme.font(settings.defaultFontStyle, size: 16, weight: .medium))
                                        Spacer()
                                        Text(revision.createdAt.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption2)
                                            .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                                    }

                                    if !revision.body.isEmpty {
                                        Text(revision.body)
                                            .font(FolioTheme.font(settings.defaultFontStyle, size: 13))
                                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                                            .lineLimit(3)
                                    }

                                    HStack {
                                        if !revision.note.isEmpty {
                                            Text(revision.note)
                                                .font(.caption2)
                                                .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                                        }
                                        Spacer()
                                        Text(settings.localized("editor.revisions.view_diff"))
                                            .font(.caption2)
                                            .foregroundStyle(FolioTheme.accentLiterary(for: colorScheme))
                                    }
                                    .padding(.top, 2)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
            }
            .navigationTitle(settings.localized("editor.revisions.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(settings.localized("editor.revisions.save_now")) {
                        PoemService.recordRevisionIfNeeded(
                            for: poem,
                            note: settings.localized("editor.revisions.note.manual"),
                            force: true,
                            in: modelContext
                        )
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        dismiss()
                    }
                }
            }
            .alert(
                settings.localized("editor.revisions.restore"),
                isPresented: Binding(
                    get: { revisionToRestore != nil },
                    set: { if !$0 { revisionToRestore = nil } }
                ),
                presenting: revisionToRestore
            ) { revision in
                Button(settings.localized("editor.revisions.restore"), role: .destructive) {
                    PoemService.restoreRevision(
                        revision,
                        to: poem,
                        backupNote: settings.localized("editor.revisions.note.restore_backup"),
                        in: modelContext
                    )
                    revisionToRestore = nil
                    dismiss()
                }
                Button(settings.localized("manuscripts.cancel"), role: .cancel) {
                    revisionToRestore = nil
                }
            } message: { _ in
                Text(settings.localized("editor.revisions.restore.confirm"))
            }
        }
    }
}

private struct PoemRevisionDetailView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.colorScheme) private var colorScheme

    let poem: Poem
    let revision: PoemRevision
    let onRestore: () -> Void

    @State private var showDiff = true

    private var diffLines: [RevisionDiffLine] {
        PoemService.computeLineDiff(from: revision.body, to: poem.body)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("", selection: $showDiff) {
                    Text(settings.localized("editor.revisions.diff_mode")).tag(true)
                    Text(settings.localized("editor.revisions.full_mode")).tag(false)
                }
                .pickerStyle(.segmented)

                Text(revision.title.isEmpty ? settings.localized("manuscripts.untitled") : revision.title)
                    .font(FolioTheme.font(settings.defaultFontStyle, size: 22, weight: .medium))

                if showDiff {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(diffLines) { line in
                            HStack(alignment: .top, spacing: 8) {
                                Text(line.kind == .added ? "+" : (line.kind == .removed ? "−" : " "))
                                    .font(.caption.monospaced())
                                    .foregroundStyle(
                                        line.kind == .added ? Color.green :
                                        (line.kind == .removed ? Color.red : FolioTheme.inkTertiary(for: colorScheme))
                                    )
                                Text(line.text.isEmpty ? " " : line.text)
                                    .font(FolioTheme.font(settings.defaultFontStyle, size: 15))
                                    .foregroundStyle(
                                        line.kind == .removed ? FolioTheme.inkTertiary(for: colorScheme) : FolioTheme.inkPrimary(for: colorScheme)
                                    )
                                    .strikethrough(line.kind == .removed)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.vertical, 2)
                            .padding(.horizontal, 6)
                            .background(
                                line.kind == .added ? Color.green.opacity(0.08) :
                                (line.kind == .removed ? Color.red.opacity(0.08) : Color.clear)
                            )
                        }
                    }
                } else {
                    Text(revision.body)
                        .font(FolioTheme.font(settings.defaultFontStyle, size: 16))
                        .lineSpacing(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(24)
        }
        .background(FolioTheme.paperBackground(for: colorScheme))
        .navigationTitle(revision.createdAt.formatted(date: .abbreviated, time: .shortened))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(settings.localized("editor.revisions.restore")) {
                    onRestore()
                }
            }
        }
    }
}

// MARK: - Collect Poem Sheet (Add to Existing or Create New Collection)

struct CollectPoemSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \Collection.updatedAt, order: .reverse) private var collections: [Collection]
    @Query private var profiles: [AuthorProfile]

    let poem: Poem
    @State private var newCollectionTitle: String = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) {
                        TextField(settings.localized("editor.collect.new_title"), text: $newCollectionTitle)
                        Button(settings.localized("editor.collect.create_and_add")) {
                            createAndAdd()
                        }
                        .disabled(newCollectionTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section {
                    if collections.isEmpty {
                        Text(settings.localized("editor.collect.empty"))
                            .font(.subheadline)
                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                    } else {
                        ForEach(collections) { collection in
                            let isIncluded = poem.collections.contains { $0.id == collection.id }
                            Button {
                                if isIncluded {
                                    PoemService.removePoem(poem, from: collection, in: modelContext)
                                } else {
                                    PoemService.addPoem(poem, to: collection, in: modelContext)
                                }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(collection.title.isEmpty ? settings.localized("manuscripts.untitled") : collection.title)
                                            .foregroundStyle(FolioTheme.inkPrimary(for: colorScheme))
                                        Text(settings.localizedFormat("bookshelf.item_count", collection.items.count))
                                            .font(.caption)
                                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                                    }
                                    Spacer()
                                    if isIncluded {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(FolioTheme.accentLiterary(for: colorScheme))
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle(settings.localized("editor.collect.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        dismiss()
                    }
                }
            }
        }
    }

    private func createAndAdd() {
        let trimmed = newCollectionTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let authorName = profiles.first?.penName ?? ""
        let collection = PoemService.createCollection(title: trimmed, authorName: authorName, in: modelContext)
        PoemService.addPoem(poem, to: collection, in: modelContext)
        newCollectionTitle = ""
    }
}
