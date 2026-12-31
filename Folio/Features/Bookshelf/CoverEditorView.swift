import SwiftUI
import SwiftData
import PhotosUI
import FolioCore

struct CoverEditorView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @Bindable var collection: Collection

    @State private var style: CoverStyle = .default
    @State private var title: String = ""
    @State private var subtitle: String = ""
    @State private var authorName: String = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var hasLoaded = false

    private let colorSwatches: [(name: String, bg: String, accent: String, text: String)] = [
        ("素纸", "#F6F1E6", "#7A5C43", "#1E1D1A"),
        ("宣白", "#FAF8F4", "#8C3B2B", "#161614"),
        ("墨绿", "#2C3531", "#C9B38C", "#F2EDE2"),
        ("藏青", "#273444", "#B8A99A", "#F4F1EA"),
        ("绛红", "#5E2B2B", "#D9C3A3", "#F7F2EA"),
        ("炭黑", "#1C1C1A", "#A89F91", "#EAE6DF")
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Live Book Cover Preview
                ZStack {
                    FolioTheme.surfaceSecondary(for: colorScheme)
                    BookCoverView(
                        title: title,
                        subtitle: subtitle,
                        authorName: authorName,
                        coverStyle: style,
                        untitledLabel: settings.localized("manuscripts.untitled")
                    )
                    .frame(height: 240)
                    .padding(.vertical, 18)
                }
                .frame(maxWidth: .infinity)

                Rectangle()
                    .fill(FolioTheme.hairline(for: colorScheme))
                    .frame(height: 0.5)

                Form {
                    Section(settings.localized("cover.section.template")) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(CoverTemplate.allCases) { template in
                                    let isSelected = style.template == template
                                    Button {
                                        var preset = CoverStyle.preset(for: template)
                                        preset.imageData = style.imageData
                                        preset.imageCropScale = style.imageCropScale
                                        preset.imageCropOffsetX = style.imageCropOffsetX
                                        preset.imageCropOffsetY = style.imageCropOffsetY
                                        style = preset
                                        persistChanges()
                                    } label: {
                                        VStack(spacing: 6) {
                                            BookCoverView(
                                                title: title.isEmpty ? "成册" : title,
                                                subtitle: "",
                                                authorName: "",
                                                coverStyle: CoverStyle.preset(for: template),
                                                untitledLabel: settings.localized("manuscripts.untitled")
                                            )
                                            .frame(width: 56)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 2)
                                                    .strokeBorder(isSelected ? FolioTheme.accentLiterary(for: colorScheme) : .clear, lineWidth: 2)
                                            )

                                            Text(settings.localized("cover.template.\(template.rawValue)"))
                                                .font(.caption2)
                                                .foregroundStyle(isSelected ? FolioTheme.accentLiterary(for: colorScheme) : FolioTheme.inkSecondary(for: colorScheme))
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }

                    Section(settings.localized("cover.section.text")) {
                        TextField(settings.localized("collection.metadata.title"), text: $title)
                        TextField(settings.localized("collection.metadata.subtitle"), text: $subtitle)
                        TextField(settings.localized("collection.metadata.author"), text: $authorName)
                    }

                    Section(settings.localized("cover.section.colors")) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                ForEach(colorSwatches, id: \.bg) { swatch in
                                    Button {
                                        style.backgroundColorHex = swatch.bg
                                        style.accentColorHex = swatch.accent
                                        style.textColorHex = swatch.text
                                        persistChanges()
                                    } label: {
                                        Circle()
                                            .fill(Color(hex: swatch.bg))
                                            .frame(width: 30, height: 30)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(
                                                        style.backgroundColorHex == swatch.bg
                                                        ? FolioTheme.accentLiterary(for: colorScheme)
                                                        : FolioTheme.hairline(for: colorScheme),
                                                        lineWidth: style.backgroundColorHex == swatch.bg ? 2 : 0.75
                                                    )
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }

                    Section(settings.localized("cover.section.image")) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label(
                                settings.localized(style.imageData == nil ? "node.editor.select_image" : "node.editor.change_image"),
                                systemImage: "photo"
                            )
                        }
                        .onChange(of: selectedPhotoItem) { _, newItem in
                            Task {
                                if let data = try? await newItem?.loadTransferable(type: Data.self) {
                                    style.imageData = data
                                    style.imageCropScale = 1.0
                                    style.imageCropOffsetX = 0
                                    style.imageCropOffsetY = 0
                                    persistChanges()
                                }
                            }
                        }

                        if style.imageData != nil {
                            HStack {
                                Text(settings.localized("cover.image.zoom"))
                                Slider(value: $style.imageCropScale, in: 1.0...2.5, step: 0.05)
                            }
                            HStack {
                                Text(settings.localized("cover.image.offset_x"))
                                Slider(value: $style.imageCropOffsetX, in: -80...80, step: 2)
                            }
                            HStack {
                                Text(settings.localized("cover.image.offset_y"))
                                Slider(value: $style.imageCropOffsetY, in: -80...80, step: 2)
                            }
                            Button(settings.localized("cover.image.remove"), role: .destructive) {
                                style.imageData = nil
                                persistChanges()
                            }
                        }
                    }

                    Section(settings.localized("cover.section.typography")) {
                        Picker(settings.localized("typesetting.font"), selection: $style.fontStyle) {
                            ForEach(FolioFontStyle.allCases) { font in
                                Text(settings.localized(font.localizationKey)).tag(font)
                            }
                        }

                        HStack {
                            Text(settings.localized("cover.title_size"))
                            Spacer()
                            Text("\(Int(style.titleFontSize)) pt")
                                .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                        }
                        Slider(value: $style.titleFontSize, in: 18...38, step: 1)

                        HStack {
                            Text(settings.localized("typesetting.letter_spacing"))
                            Spacer()
                            Text(String(format: "%.1f", style.letterSpacing))
                                .foregroundStyle(FolioTheme.inkSecondary(for: colorScheme))
                        }
                        Slider(value: $style.letterSpacing, in: 0...6, step: 0.5)

                        Picker(settings.localized("typesetting.alignment"), selection: $style.textAlignment) {
                            ForEach(FolioTextAlignment.allCases) { align in
                                Text(settings.localized("alignment.\(align.rawValue)")).tag(align)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker(settings.localized("cover.vertical_position"), selection: $style.verticalPosition) {
                            ForEach(CoverTextPosition.allCases) { pos in
                                Text(settings.localized("cover.position.\(pos.rawValue)")).tag(pos)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }
            .navigationTitle(settings.localized("cover.editor.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        persistChanges()
                        dismiss()
                    }
                }
            }
            .onAppear {
                style = collection.coverStyle
                title = collection.title
                subtitle = collection.subtitle
                authorName = collection.authorName
                hasLoaded = true
            }
            .onChange(of: style) { _, _ in if hasLoaded { persistChanges() } }
            .onChange(of: title) { _, _ in if hasLoaded { persistChanges() } }
            .onChange(of: subtitle) { _, _ in if hasLoaded { persistChanges() } }
            .onChange(of: authorName) { _, _ in if hasLoaded { persistChanges() } }
        }
    }

    private func persistChanges() {
        collection.coverStyle = style
        collection.title = title
        collection.subtitle = subtitle
        collection.authorName = authorName
        collection.updatedAt = Date()
        try? modelContext.save()
    }
}
