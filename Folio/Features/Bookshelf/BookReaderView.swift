import SwiftUI
import SwiftData
import FolioCore

struct BookReaderView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    private let collection: Collection?
    private let edition: Edition?
    private let giftEdition: GiftEdition?

    @State private var currentPageIndex: Int = 0
    @State private var showToolbar: Bool = false
    @State private var showTOCSheet: Bool = false
    @State private var showReaderSettings: Bool = false
    @State private var showEditCollection: Bool = false
    @State private var hasRestoredProgress: Bool = false

    @AppStorage("reader.darkMode") private var darkReadingMode: Bool = false
    @AppStorage("reader.fontScale") private var fontScale: Double = 1.0
    @State private var zoomScale: CGFloat = 1.0
    @GestureState private var gestureZoom: CGFloat = 1.0

    init(collection: Collection) {
        self.collection = collection
        self.edition = nil
        self.giftEdition = nil
    }

    init(edition: Edition, giftEdition: GiftEdition? = nil) {
        self.collection = nil
        self.edition = edition
        self.giftEdition = giftEdition
    }

    private var readerPreferences: ReaderPreferences {
        ReaderPreferences(darkReadingMode: darkReadingMode, fontScale: fontScale)
    }

    private var bookTitle: String {
        if let edition { return edition.collectionTitle }
        return collection?.title ?? ""
    }

    private var bookSubtitle: String {
        if let edition { return edition.collectionSubtitle }
        return collection?.subtitle ?? ""
    }

    private var bookAuthor: String {
        if let edition { return edition.authorName }
        return collection?.authorName ?? ""
    }

    private var bookCoverStyle: CoverStyle {
        if let edition { return edition.coverStyle }
        return collection?.coverStyle ?? .default
    }

    private var bookTypesettingStyle: TypesettingStyle {
        if let edition { return edition.typesettingStyle }
        return collection?.typesettingStyle ?? .default
    }

    private var progressKey: String {
        if let edition { return ReadingProgressService.targetKey(forEdition: edition.id) }
        if let collection { return ReadingProgressService.targetKey(for: collection.id) }
        return ""
    }

    private func makeBookInput() -> PaginationBookInput {
        if let edition {
            return PaginationBookInput(
                edition: edition,
                giftEdition: giftEdition,
                giftTitleLabel: settings.localized("gift.dedication_page_title")
            )
        }
        if let collection {
            return PaginationBookInput(
                collection: collection,
                untitledLabel: settings.localized("manuscripts.untitled")
            )
        }
        return PaginationBookInput(
            title: "",
            subtitle: "",
            authorName: "",
            summary: "",
            coverStyle: .default,
            typesettingStyle: .default,
            items: []
        )
    }

    var body: some View {
        GeometryReader { geo in
            let isTwoPageSpread = geo.size.width >= 760
            // Always paginate using the book's fixed physical BookTrimSize so page breaks & TOC match across all devices.
            let paginated = BookLayoutEngine.shared.layout(
                input: makeBookInput(),
                pageSize: bookTypesettingStyle.bookTrimSize.pointSize,
                readerPreferences: readerPreferences,
                labels: PaginationLabels(
                    untitled: settings.localized("manuscripts.untitled"),
                    preface: settings.localized("node.kind.preface"),
                    dedication: settings.localized("node.kind.dedication"),
                    afterword: settings.localized("node.kind.afterword"),
                    tableOfContents: settings.localized("toc.title"),
                    chapterFormat: settings.localized("toc.chapter_prefix")
                )
            )
            let trimSize = bookTypesettingStyle.bookTrimSize.pointSize
            let singlePageWidth = isTwoPageSpread ? geo.size.width / 2 : geo.size.width
            let fitScale = min(singlePageWidth / trimSize.width, geo.size.height / trimSize.height)
            let renderedPageSize = CGSize(width: trimSize.width * fitScale, height: trimSize.height * fitScale)
            let totalPages = max(1, paginated.pages.count)
            let spreadCount = isTwoPageSpread ? max(1, Int(ceil(Double(totalPages) / 2.0))) : totalPages

            ZStack {
                (darkReadingMode ? Color(hex: "#161614") : Color(hex: bookTypesettingStyle.paperColorHex))
                    .ignoresSafeArea()

                TabView(selection: Binding(
                    get: { isTwoPageSpread ? currentPageIndex / 2 : currentPageIndex },
                    set: { newTab in
                        currentPageIndex = isTwoPageSpread ? min(totalPages - 1, newTab * 2) : newTab
                    }
                )) {
                    if isTwoPageSpread {
                        ForEach(0..<spreadCount, id: \.self) { spreadIdx in
                            let leftIdx = spreadIdx * 2
                            let rightIdx = leftIdx + 1
                            HStack(spacing: 0) {
                                BookPageView(
                                    page: paginated.pages[leftIdx],
                                    bookTitle: bookTitle,
                                    bookSubtitle: bookSubtitle,
                                    bookAuthor: bookAuthor,
                                    coverStyle: bookCoverStyle,
                                    baseTypesetting: bookTypesettingStyle,
                                    readerPreferences: readerPreferences,
                                    untitledLabel: settings.localized("manuscripts.untitled"),
                                    tocTitleLabel: settings.localized("toc.title"),
                                    chapterFormat: settings.localized("toc.chapter_prefix"),
                                    onSelectTOCEntry: { entry in
                                        jumpToPage(entry.pageIndex)
                                    }
                                )
                                .frame(width: renderedPageSize.width, height: renderedPageSize.height)

                                Rectangle()
                                    .fill(Color.black.opacity(darkReadingMode ? 0.35 : 0.08))
                                    .frame(width: 1, height: renderedPageSize.height)

                                if rightIdx < totalPages {
                                    BookPageView(
                                        page: paginated.pages[rightIdx],
                                        bookTitle: bookTitle,
                                        bookSubtitle: bookSubtitle,
                                        bookAuthor: bookAuthor,
                                        coverStyle: bookCoverStyle,
                                        baseTypesetting: bookTypesettingStyle,
                                        readerPreferences: readerPreferences,
                                        untitledLabel: settings.localized("manuscripts.untitled"),
                                        tocTitleLabel: settings.localized("toc.title"),
                                        chapterFormat: settings.localized("toc.chapter_prefix"),
                                        onSelectTOCEntry: { entry in
                                            jumpToPage(entry.pageIndex)
                                        }
                                    )
                                    .frame(width: renderedPageSize.width, height: renderedPageSize.height)
                                } else {
                                    (darkReadingMode ? Color(hex: "#161614") : Color(hex: bookTypesettingStyle.paperColorHex))
                                        .frame(width: renderedPageSize.width, height: renderedPageSize.height)
                                }
                            }
                            .tag(spreadIdx)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                toggleToolbar()
                            }
                        }
                    } else {
                        ForEach(paginated.pages) { page in
                            BookPageView(
                                page: page,
                                bookTitle: bookTitle,
                                bookSubtitle: bookSubtitle,
                                bookAuthor: bookAuthor,
                                coverStyle: bookCoverStyle,
                                baseTypesetting: bookTypesettingStyle,
                                readerPreferences: readerPreferences,
                                untitledLabel: settings.localized("manuscripts.untitled"),
                                tocTitleLabel: settings.localized("toc.title"),
                                chapterFormat: settings.localized("toc.chapter_prefix"),
                                onSelectTOCEntry: { entry in
                                    jumpToPage(entry.pageIndex)
                                }
                            )
                            .frame(width: renderedPageSize.width, height: renderedPageSize.height)
                            .tag(page.id)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                toggleToolbar()
                            }
                        }
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .scaleEffect(max(1.0, min(2.2, zoomScale * gestureZoom)))
                .gesture(
                    MagnificationGesture()
                        .updating($gestureZoom) { value, state, _ in
                            state = value
                        }
                        .onEnded { value in
                            zoomScale = max(1.0, min(2.2, zoomScale * value))
                        }
                )
                .ignoresSafeArea()
                .onAppear {
                    if !hasRestoredProgress {
                        if let saved = ReadingProgressService.loadProgress(for: progressKey, in: modelContext) {
                            currentPageIndex = min(max(0, saved.currentPageIndex), totalPages - 1)
                        }
                        hasRestoredProgress = true
                    }
                }
                .onChange(of: currentPageIndex) { _, newValue in
                    let clamped = min(max(0, newValue), totalPages - 1)
                    if clamped != newValue {
                        currentPageIndex = clamped
                    }
                    ReadingProgressService.saveProgress(
                        targetKey: progressKey,
                        currentPageIndex: clamped,
                        totalPages: totalPages,
                        in: modelContext
                    )
                }

                if showToolbar {
                    readerOverlay(paginated: paginated)
                        .transition(.opacity)
                }
            }
            .sheet(isPresented: $showTOCSheet) {
                readerTOCSheet(entries: paginated.tocEntries)
            }
            .sheet(isPresented: $showReaderSettings) {
                readerSettingsSheet
            }
            .navigationDestination(isPresented: $showEditCollection) {
                if let collection {
                    CollectionDetailView(collection: collection)
                }
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .statusBarHidden(!showToolbar)
    }

    private func toggleToolbar() {
        if reduceMotion {
            showToolbar.toggle()
        } else {
            withAnimation(.easeInOut(duration: 0.2)) {
                showToolbar.toggle()
            }
        }
    }

    private func jumpToPage(_ index: Int) {
        if reduceMotion {
            currentPageIndex = index
        } else {
            withAnimation(.easeInOut(duration: 0.25)) {
                currentPageIndex = index
            }
        }
    }

    private func readerOverlay(paginated: PaginatedBook) -> some View {
        VStack {
            HStack(spacing: 14) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .medium))
                }

                Text(bookTitle.isEmpty ? settings.localized("manuscripts.untitled") : bookTitle)
                    .font(FolioTheme.font(.songti, size: 16, weight: .medium))
                    .lineLimit(1)

                if let edition {
                    Text(edition.versionNumber)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.secondary.opacity(0.2)))
                }

                Spacer()

                if collection != nil {
                    Button {
                        showEditCollection = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel(settings.localized("reader.edit_collection"))
                }

                Button {
                    showReaderSettings = true
                } label: {
                    Image(systemName: "textformat.size")
                }
                .accessibilityLabel(settings.localized("reader.settings.title"))
            }
            .foregroundStyle(darkReadingMode ? Color(hex: "#EAE6DF") : Color(hex: "#1E1D1A"))
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial)

            Spacer()

            VStack(spacing: 10) {
                HStack(spacing: 16) {
                    Button {
                        showTOCSheet = true
                    } label: {
                        Label(settings.localized("toc.title"), systemImage: "list.bullet")
                            .font(.subheadline)
                    }

                    Spacer()

                    Button {
                        if currentPageIndex > 0 {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                currentPageIndex -= 1
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .disabled(currentPageIndex <= 0)

                    Text("\(currentPageIndex + 1) / \(max(1, paginated.pages.count))")
                        .font(.caption)
                        .monospacedDigit()

                    Button {
                        if currentPageIndex < paginated.pages.count - 1 {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                currentPageIndex += 1
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(currentPageIndex >= paginated.pages.count - 1)
                }
            }
            .foregroundStyle(darkReadingMode ? Color(hex: "#EAE6DF") : Color(hex: "#1E1D1A"))
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(.ultraThinMaterial)
        }
    }

    private func readerTOCSheet(entries: [PaginatedTOCEntry]) -> some View {
        NavigationStack {
            List {
                if entries.isEmpty {
                    Text(settings.localized("toc.empty"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(entries) { entry in
                        Button {
                            currentPageIndex = entry.pageIndex
                            showTOCSheet = false
                            showToolbar = false
                        } label: {
                            HStack {
                                if entry.kind == .chapter, let num = entry.chapterNumber {
                                    Text(settings.localizedFormat("toc.chapter_prefix", num, entry.title))
                                        .font(FolioTheme.font(.songti, size: 16, weight: .medium))
                                } else {
                                    Text(entry.title)
                                        .font(FolioTheme.font(.songti, size: 15))
                                        .padding(.leading, CGFloat(entry.indentLevel) * 18)
                                }
                                Spacer()
                                Text("\(entry.displayPageNumber)")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle(settings.localized("toc.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        showTOCSheet = false
                    }
                }
            }
        }
    }

    private var readerSettingsSheet: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(settings.localized("reader.settings.dark_mode"), isOn: $darkReadingMode)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(settings.localized("reader.settings.font_scale"))
                            Spacer()
                            Text("\(Int(fontScale * 100))%")
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $fontScale, in: 0.85...1.35, step: 0.05)
                    }
                } footer: {
                    Text(settings.localized("reader.settings.footer"))
                }
            }
            .navigationTitle(settings.localized("reader.settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(settings.localized("editor.metadata.done")) {
                        showReaderSettings = false
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
