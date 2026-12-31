import SwiftUI
import SwiftData
import UIKit
import FolioCore

private enum PoemCardAspect: String, CaseIterable, Identifiable {
    case autoFit
    case square
    case portrait
    var id: String { rawValue }
}

private enum PoemCardFormat: String, CaseIterable, Identifiable {
    case png
    case jpeg
    var id: String { rawValue }
}

struct PoemImageCardView: View {
    let title: String
    let bodyText: String
    let epigraph: String
    let authorName: String
    let dateText: String
    let collectionName: String
    let fontStyle: FolioFontStyle
    let paperHex: String
    let textHex: String
    let alignment: FolioTextAlignment
    let padding: Double
    let showTitle: Bool
    let showAuthor: Bool
    let showDate: Bool
    let showCollection: Bool
    let aspectRatio: CGFloat? // nil = autoFit

    private var horizontalAlign: HorizontalAlignment {
        switch alignment {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    private var textAlign: TextAlignment {
        switch alignment {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    var body: some View {
        let content = VStack(alignment: horizontalAlign, spacing: 18) {
            if aspectRatio != nil {
                Spacer(minLength: 0)
            }

            if showTitle && !title.isEmpty {
                Text(title)
                    .font(FolioTheme.font(fontStyle, size: 22, weight: .medium))
                    .foregroundStyle(Color(hex: textHex))
                    .multilineTextAlignment(textAlign)
            }

            if !epigraph.isEmpty {
                Text(epigraph)
                    .font(FolioTheme.font(fontStyle, size: 13))
                    .italic()
                    .foregroundStyle(Color(hex: textHex).opacity(0.65))
                    .multilineTextAlignment(textAlign)
            }

            Text(bodyText)
                .font(FolioTheme.font(fontStyle, size: 16))
                .lineSpacing(8)
                .foregroundStyle(Color(hex: textHex))
                .multilineTextAlignment(textAlign)
                .frame(maxWidth: .infinity, alignment: Alignment(horizontal: horizontalAlign, vertical: .top))

            if showAuthor || showDate || showCollection {
                VStack(alignment: horizontalAlign, spacing: 4) {
                    Rectangle()
                        .fill(Color(hex: textHex).opacity(0.18))
                        .frame(width: 28, height: 0.75)
                        .padding(.bottom, 6)

                    if showAuthor && !authorName.isEmpty {
                        Text(authorName)
                            .font(FolioTheme.font(fontStyle, size: 13))
                            .foregroundStyle(Color(hex: textHex).opacity(0.78))
                    }

                    let metaParts = [
                        showCollection && !collectionName.isEmpty ? "《\(collectionName)》" : nil,
                        showDate && !dateText.isEmpty ? dateText : nil
                    ].compactMap { $0 }

                    if !metaParts.isEmpty {
                        Text(metaParts.joined(separator: " · "))
                            .font(.caption2)
                            .foregroundStyle(Color(hex: textHex).opacity(0.55))
                    }
                }
                .padding(.top, 10)
            }

            if aspectRatio != nil {
                Spacer(minLength: 0)
            }
        }
        .padding(padding)
        .frame(width: 360)
        .frame(minHeight: aspectRatio.map { 360 / $0 })
        .background(Color(hex: paperHex))

        return content
    }
}

private final class PhotoAlbumSaver: NSObject {
    var onComplete: ((Error?) -> Void)?

    func save(_ image: UIImage, completion: @escaping (Error?) -> Void) {
        self.onComplete = completion
        UIImageWriteToSavedPhotosAlbum(image, self, #selector(handleFinish(_:didFinishSavingWithError:contextInfo:)), nil)
    }

    @objc private func handleFinish(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeMutableRawPointer?) {
        onComplete?(error)
    }
}

struct PoemImageShareSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Query private var profiles: [AuthorProfile]

    let poem: Poem

    @State private var fontStyle: FolioFontStyle = .songti
    @State private var paperHex: String = "#FAF8F4"
    @State private var textHex: String = "#1E1D1A"
    @State private var alignment: FolioTextAlignment = .leading
    @State private var padding: Double = 32
    @State private var aspect: PoemCardAspect = .autoFit
    @State private var format: PoemCardFormat = .png

    @State private var showTitle: Bool = true
    @State private var showAuthor: Bool = true
    @State private var showDate: Bool = true
    @State private var showCollection: Bool = true

    @State private var exportedURL: URL?
    @State private var statusMessage: String?
    @State private var saver = PhotoAlbumSaver()

    private let paperPresets: [(name: String, paper: String, text: String)] = [
        ("宣白", "#FAF8F4", "#1E1D1A"),
        ("米黄", "#F6F1E6", "#23201B"),
        ("青灰", "#EEF1EE", "#1E2220"),
        ("墨黑", "#171615", "#EAE6DF")
    ]

    private var cardAspectRatio: CGFloat? {
        switch aspect {
        case .autoFit: return nil
        case .square: return 1.0
        case .portrait: return 3.0 / 4.0
        }
    }

    private var cardView: PoemImageCardView {
        let displayTitle = poem.isUntitled ? settings.localized("manuscripts.untitled") : poem.title
        let author = profiles.first?.penName ?? ""
        let collectionName = poem.collections.first?.title ?? ""
        return PoemImageCardView(
            title: displayTitle,
            bodyText: poem.body,
            epigraph: poem.epigraph,
            authorName: author,
            dateText: poem.writtenAt.formatted(date: .abbreviated, time: .omitted),
            collectionName: collectionName,
            fontStyle: fontStyle,
            paperHex: paperHex,
            textHex: textHex,
            alignment: alignment,
            padding: padding,
            showTitle: showTitle,
            showAuthor: showAuthor,
            showDate: showDate,
            showCollection: showCollection,
            aspectRatio: cardAspectRatio
        )
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    cardView
                        .overlay(
                            Rectangle()
                                .strokeBorder(FolioTheme.hairline(for: colorScheme), lineWidth: 0.75)
                        )
                        .padding(20)
                }
                .frame(maxHeight: 300)
                .background(FolioTheme.surfaceSecondary(for: colorScheme))

                Rectangle()
                    .fill(FolioTheme.hairline(for: colorScheme))
                    .frame(height: 0.5)

                Form {
                    Section(settings.localized("poem_card.section.style")) {
                        Picker(settings.localized("typesetting.font"), selection: $fontStyle) {
                            ForEach(FolioFontStyle.allCases) { f in
                                Text(settings.localized(f.localizationKey)).tag(f)
                            }
                        }

                        HStack(spacing: 14) {
                            ForEach(paperPresets, id: \.paper) { preset in
                                Button {
                                    paperHex = preset.paper
                                    textHex = preset.text
                                } label: {
                                    Circle()
                                        .fill(Color(hex: preset.paper))
                                        .frame(width: 28, height: 28)
                                        .overlay(
                                            Circle().strokeBorder(
                                                paperHex == preset.paper ? FolioTheme.accentLiterary(for: colorScheme) : FolioTheme.hairline(for: colorScheme),
                                                lineWidth: paperHex == preset.paper ? 2 : 0.75
                                            )
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Picker(settings.localized("typesetting.alignment"), selection: $alignment) {
                            ForEach(FolioTextAlignment.allCases) { a in
                                Text(settings.localized("alignment.\(a.rawValue)")).tag(a)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker(settings.localized("poem_card.aspect"), selection: $aspect) {
                            Text(settings.localized("poem_card.aspect.auto")).tag(PoemCardAspect.autoFit)
                            Text(settings.localized("poem_card.aspect.square")).tag(PoemCardAspect.square)
                            Text(settings.localized("poem_card.aspect.portrait")).tag(PoemCardAspect.portrait)
                        }
                        .pickerStyle(.segmented)

                        Slider(value: $padding, in: 20...56, step: 4) {
                            Text(settings.localized("poem_card.padding"))
                        }
                    }

                    Section(settings.localized("poem_card.section.meta")) {
                        Toggle(settings.localized("poem_card.show_title"), isOn: $showTitle)
                        Toggle(settings.localized("poem_card.show_author"), isOn: $showAuthor)
                        Toggle(settings.localized("poem_card.show_date"), isOn: $showDate)
                        Toggle(settings.localized("poem_card.show_collection"), isOn: $showCollection)
                    }

                    Section(settings.localized("poem_card.section.export")) {
                        Picker(settings.localized("poem_card.format"), selection: $format) {
                            Text("PNG").tag(PoemCardFormat.png)
                            Text("JPEG").tag(PoemCardFormat.jpeg)
                        }
                        .pickerStyle(.segmented)

                        Button {
                            saveToPhotos()
                        } label: {
                            Label(settings.localized("poem_card.save_photos"), systemImage: "photo.on.rectangle")
                        }

                        if let url = exportedURL {
                            ShareLink(item: url) {
                                Label(settings.localized("poem_card.share"), systemImage: "square.and.arrow.up")
                            }
                        } else {
                            Button {
                                _ = generateImageFile()
                            } label: {
                                Label(settings.localized("poem_card.prepare_share"), systemImage: "square.and.arrow.up")
                            }
                        }

                        if let statusMessage {
                            Text(statusMessage)
                                .font(.caption)
                                .foregroundStyle(FolioTheme.accentLiterary(for: colorScheme))
                        }
                    }
                }
            }
            .navigationTitle(settings.localized("poem_card.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        dismiss()
                    }
                }
            }
            .onAppear {
                fontStyle = settings.defaultFontStyle
                _ = generateImageFile()
            }
        }
    }

    private func renderUIImage() -> UIImage? {
        let renderer = ImageRenderer(content: cardView)
        renderer.scale = 3.0
        return renderer.uiImage
    }

    private func generateImageFile() -> URL? {
        guard let image = renderUIImage() else { return nil }
        let data: Data? = (format == .png) ? image.pngData() : image.jpegData(compressionQuality: 0.92)
        guard let data else { return nil }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("FolioExports", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let titlePart = (poem.isUntitled ? "Poem" : poem.title).replacingOccurrences(of: "/", with: "-")
        let ext = format.rawValue
        let fileName = "\(titlePart)-\(UUID().uuidString.prefix(4)).\(ext)"
        let url = dir.appendingPathComponent(fileName)
        do {
            try data.write(to: url)
            exportedURL = url
            let record = ExportRecord(
                kind: .poemImage,
                title: poem.isUntitled ? settings.localized("manuscripts.untitled") : poem.title,
                fileName: fileName,
                fileSizeBytes: Int64(data.count)
            )
            modelContext.insert(record)
            try? modelContext.save()
            return url
        } catch {
            statusMessage = error.localizedDescription
            return nil
        }
    }

    private func saveToPhotos() {
        guard let image = renderUIImage() else { return }
        saver.save(image) { error in
            DispatchQueue.main.async {
                if let error {
                    statusMessage = error.localizedDescription
                } else {
                    statusMessage = settings.localized("poem_card.saved_photos")
                }
            }
        }
    }
}
