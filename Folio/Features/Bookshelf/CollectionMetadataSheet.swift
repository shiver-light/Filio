import SwiftUI
import SwiftData
import FolioCore
import DesignSystem

struct CollectionMetadataSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query private var profiles: [AuthorProfile]

    let collection: Collection?
    var onCreated: ((Collection) -> Void)?

    @State private var title: String = ""
    @State private var subtitle: String = ""
    @State private var authorName: String = ""
    @State private var summary: String = ""
    @State private var isMoreExpanded: Bool = false

    private var isEditing: Bool { collection != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section(settings.localized("collection.metadata.title")) {
                    TextField(
                        "",
                        text: $title,
                        prompt: Text(settings.localized("collection.metadata.title.placeholder"))
                    )
                }

                Section {
                    DisclosureGroup(
                        settings.localized("collection.metadata.more_info"),
                        isExpanded: $isMoreExpanded
                    ) {
                        TextField(
                            settings.localized("collection.metadata.subtitle"),
                            text: $subtitle,
                            prompt: Text(settings.localized("collection.metadata.subtitle.placeholder"))
                        )
                        TextField(
                            settings.localized("collection.metadata.author"),
                            text: $authorName,
                            prompt: Text(settings.localized("collection.metadata.author.placeholder"))
                        )
                        TextField(
                            settings.localized("collection.metadata.summary"),
                            text: $summary,
                            prompt: Text(settings.localized("collection.metadata.summary.placeholder")),
                            axis: .vertical
                        )
                        .lineLimit(3...6)
                    }
                }
            }
            .navigationTitle(settings.localized(isEditing ? "collection.metadata.edit_title" : "collection.metadata.new_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(settings.localized("manuscripts.cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized(isEditing ? "collection.metadata.save" : "collection.metadata.create")) {
                        save()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let collection {
                    title = collection.title
                    subtitle = collection.subtitle
                    authorName = collection.authorName
                    summary = collection.summary
                    isMoreExpanded = true
                } else {
                    authorName = profiles.first?.penName ?? ""
                    isMoreExpanded = false
                }
            }
        }
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        if let collection {
            CollectionService.updateMetadata(
                for: collection,
                title: trimmedTitle,
                subtitle: subtitle,
                authorName: authorName,
                summary: summary,
                in: modelContext
            )
            dismiss()
        } else {
            let created = CollectionService.createCollection(
                title: trimmedTitle,
                subtitle: subtitle,
                authorName: authorName,
                summary: summary,
                in: modelContext
            )
            dismiss()
            onCreated?(created)
        }
    }
}
