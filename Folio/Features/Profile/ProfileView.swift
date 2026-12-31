import SwiftUI
import SwiftData
import FolioCore

struct ProfileView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Query private var profiles: [AuthorProfile]
    @Query private var exportRecords: [ExportRecord]

    @State private var penName: String = ""
    @State private var bio: String = ""
    @State private var hasLoaded = false

    private var profile: AuthorProfile? {
        profiles.first
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(settings.localized("profile.section.author")) {
                    TextField(settings.localized("profile.pen_name"), text: $penName, prompt: Text(settings.localized("profile.pen_name.placeholder")))
                        .onChange(of: penName) { _, newValue in
                            guard hasLoaded, let profile else { return }
                            profile.penName = newValue
                            profile.updatedAt = Date()
                            try? modelContext.save()
                        }

                    TextField(settings.localized("profile.bio"), text: $bio, prompt: Text(settings.localized("profile.bio.placeholder")), axis: .vertical)
                        .lineLimit(2...4)
                        .onChange(of: bio) { _, newValue in
                            guard hasLoaded, let profile else { return }
                            profile.bio = newValue
                            profile.updatedAt = Date()
                            try? modelContext.save()
                        }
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
                        SampleLibrarySeeder.seedOriginalSampleCollection(in: modelContext)
                    } label: {
                        Text(settings.localized("profile.seed_sample"))
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(settings.localized("profile.about"))
                            .font(FolioTheme.font(.songti, size: 15))
                        Text(settings.localized("profile.about.tagline"))
                            .font(.caption)
                            .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                    }
                    .padding(.vertical, 4)
                }
            }
            .scrollContentBackground(.hidden)
            .background(FolioTheme.paperBackground(for: colorScheme))
            .navigationTitle(settings.localized("profile.title"))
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
