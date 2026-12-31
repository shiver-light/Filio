import SwiftUI
import SwiftData
import FolioCore
import DesignSystem

struct ProfileView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Query private var profiles: [AuthorProfile]
    @Query private var exportRecords: [ExportRecord]

    @State private var penName: String = ""
    @State private var bio: String = ""
    @State private var hasLoaded = false
    @State private var showAuthorEditor = false
    @State private var importEntryKind: BatchImportEntryKind?

    private var profile: AuthorProfile? {
        profiles.first
    }

    private var avatarInitial: String {
        let trimmed = penName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "F" : String(trimmed.prefix(1))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                FolioColors.paper(colorScheme)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack {
                        Text(settings.localized("profile.title"))
                            .font(.system(size: 32, weight: .bold))
                            .tracking(-0.8)
                            .foregroundStyle(FolioColors.inkPrimary(colorScheme))
                        Spacer()
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .padding(.bottom, 8)

                    Form {
                        Section {
                            HStack(spacing: 15) {
                                Circle()
                                    .fill(FolioColors.surface(colorScheme))
                                    .frame(width: 54, height: 54)
                                    .overlay {
                                        Text(avatarInitial)
                                            .font(.custom("Georgia", size: 26))
                                            .foregroundStyle(FolioColors.accent(colorScheme))
                                    }

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(penName.isEmpty ? "Folio" : penName)
                                        .font(.system(size: 20, weight: .semibold))
                                        .foregroundStyle(FolioColors.inkPrimary(colorScheme))
                                    Text(bio.isEmpty ? settings.localized("profile.section.author") : bio)
                                        .font(.system(size: 13))
                                        .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                                        .lineLimit(1)
                                }
                                Spacer()
                                Button(settings.localized("bookshelf.edit")) {
                                    showAuthorEditor = true
                                }
                                .font(.system(size: 15))
                                .foregroundStyle(FolioColors.accent(colorScheme))
                            }
                            .padding(.vertical, 6)
                        }

                Section(settings.localized("profile.section.writing")) {
                    Picker(settings.localized("profile.default_font"), selection: Binding(
                        get: { settings.defaultFontStyle },
                        set: { newFont in
                            settings.defaultFontStyle = newFont
                            if let profile {
                                profile.defaultFontStyle = newFont
                                try? modelContext.save()
                            }
                        }
                    )) {
                        ForEach(FolioFontStyle.allCases) { style in
                            Text(settings.localized(style.localizationKey)).tag(style)
                        }
                    }

                    Toggle(settings.localized("profile.prompt_creation"), isOn: Binding(
                        get: { settings.promptCreationEnabled },
                        set: { enabled in
                            settings.promptCreationEnabled = enabled
                            if let profile {
                                profile.promptCreationEnabled = enabled
                                try? modelContext.save()
                            }
                        }
                    ))
                }

                Section(settings.localized("profile.section.appearance")) {
                    Picker(settings.localized("profile.language"), selection: Binding(
                        get: { settings.language },
                        set: { newLang in
                            settings.language = newLang
                            if let profile {
                                profile.preferredLanguage = newLang
                                try? modelContext.save()
                            }
                        }
                    )) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(settings.localized("language.\(lang.rawValue)")).tag(lang)
                        }
                    }

                    Picker(settings.localized("profile.appearance"), selection: Binding(
                        get: { settings.appearance },
                        set: { newAppearance in
                            settings.appearance = newAppearance
                            if let profile {
                                profile.preferredAppearance = newAppearance
                                try? modelContext.save()
                            }
                        }
                    )) {
                        ForEach(AppAppearance.allCases) { mode in
                            Text(settings.localized("appearance.\(mode.rawValue)")).tag(mode)
                        }
                    }
                }

                Section(settings.localized("profile.section.library")) {
                    NavigationLink {
                        OnlineSharesManagementView()
                    } label: {
                        Text(settings.localized("online_manage.title"))
                    }

                    NavigationLink {
                        ExportRecordsListView(records: exportRecords)
                    } label: {
                        HStack {
                            Text(settings.localized("profile.exports"))
                            Spacer()
                            Text(settings.localizedFormat("profile.exports.count", exportRecords.count))
                                .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                        }
                    }

                    NavigationLink {
                        BackupRestoreView()
                    } label: {
                        Text(settings.localized("profile.backup"))
                    }

                    Button {
                        importEntryKind = .paste
                    } label: {
                        Text(settings.localized("manuscripts.import_text"))
                    }

                    Button {
                        importEntryKind = .file
                    } label: {
                        Text(settings.localized("manuscripts.import_file"))
                    }
                }

                Section {
                    HStack {
                        Spacer()
                        Text("Folio  成册")
                            .font(.custom("Georgia", size: 13))
                            .tracking(1.5)
                            .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAuthorEditor) {
                NavigationStack {
                    Form {
                        Section(settings.localized("profile.pen_name")) {
                            TextField("", text: $penName, prompt: Text(settings.localized("profile.pen_name.placeholder")))
                        }
                        Section(settings.localized("profile.bio")) {
                            TextField("", text: $bio, prompt: Text(settings.localized("profile.bio.placeholder")), axis: .vertical)
                                .lineLimit(2...4)
                        }
                    }
                    .navigationTitle(settings.localized("profile.section.author"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(settings.localized("editor.metadata.done")) {
                                if let profile {
                                    profile.penName = penName
                                    profile.bio = bio
                                    profile.updatedAt = Date()
                                    try? modelContext.save()
                                }
                                showAuthorEditor = false
                            }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
            .sheet(item: $importEntryKind) { kind in
                BatchPoemImportView(entryKind: kind)
            }
            .onAppear {
                let active = profile ?? FolioModelContainer.ensureAuthorProfile(in: modelContext)
                penName = active.penName
                bio = active.bio
                settings.sync(from: active)
                hasLoaded = true
            }
        }
    }
}

private struct ExportRecordsListView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.colorScheme) private var colorScheme
    let records: [ExportRecord]

    var body: some View {
        List {
            if records.isEmpty {
                Text(settings.localized("profile.exports.empty"))
                    .font(.subheadline)
                    .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
            } else {
                ForEach(records.sorted(by: { $0.createdAt > $1.createdAt })) { record in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(record.title)
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text(record.createdAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption2)
                                .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                        }
                        HStack {
                            Text(record.fileName)
                                .font(.caption)
                                .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                                .lineLimit(1)
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: record.fileSizeBytes, countStyle: .file))
                                .font(.caption2)
                                .foregroundStyle(FolioTheme.inkTertiary(for: colorScheme))
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle(settings.localized("profile.exports"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
