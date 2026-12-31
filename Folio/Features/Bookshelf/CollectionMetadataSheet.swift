import SwiftUI
import SwiftData
import FolioCore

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

                Section(settings.localized("collection.metadata.subtitle")) {
                    TextField(
                        "",
                        text: $subtitle,
                        prompt: Text(settings.localized("collection.metadata.subtitle.placeholder"))
                    )
                }

                Section(settings.localized("collection.metadata.author")) {
                    TextField(
                        "",
                        text: $authorName,
                        prompt: Text(settings.localized("collection.metadata.author.placeholder"))
                    )
                }

                Section(settings.localized("collection.metadata.summary")) {
                    TextField(
                        "",
                        text: $summary,
                        prompt: Text(settings.localized("collection.metadata.summary.placeholder")),
                        axis: .vertical
                    )
                    .lineLimit(3...6)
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
                } else {
                    authorName = profiles.first?.penName ?? ""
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
