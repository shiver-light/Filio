import SwiftUI
import FolioCore

/// Renders a single `BookPage` produced by `PaginationEngine`.
struct BookPageView: View {
    let page: BookPage
    let bookTitle: String
    let bookSubtitle: String
    let bookAuthor: String
    let coverStyle: CoverStyle
    let baseTypesetting: TypesettingStyle
    let readerPreferences: ReaderPreferences
    let untitledLabel: String
    let tocTitleLabel: String
    let chapterFormat: String
    var onSelectTOCEntry: ((PaginatedTOCEntry) -> Void)?

    private func effectivePaperColor(for style: TypesettingStyle) -> Color {
        readerPreferences.darkReadingMode ? Color(hex: "#161614") : Color(hex: style.paperColorHex)
    }

    private func effectiveTextColor(for style: TypesettingStyle) -> Color {
        readerPreferences.darkReadingMode ? Color(hex: "#EAE6DF") : Color(hex: style.textColorHex)
    }

    private func horizontalAlign(_ alignment: FolioTextAlignment) -> HorizontalAlignment {
        switch alignment {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    private func textAlign(_ alignment: FolioTextAlignment) -> TextAlignment {
        switch alignment {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    var body: some View {
        switch page.kind {
        case .cover:
            ZStack {
                effectivePaperColor(for: baseTypesetting)
                BookCoverView(
                    title: bookTitle,
                    subtitle: bookSubtitle,
                    authorName: bookAuthor,
                    coverStyle: coverStyle,
                    untitledLabel: untitledLabel
                )
                .padding(24)
            }

        case let .titlePage(title, subtitle, author, summary):
            ZStack {
                effectivePaperColor(for: baseTypesetting)
                VStack(spacing: 14) {
                    Spacer()
                    Text(title)
                        .font(FolioTheme.font(baseTypesetting.fontStyle, size: 28, weight: .medium))
                        .foregroundStyle(effectiveTextColor(for: baseTypesetting))
                        .multilineTextAlignment(.center)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(FolioTheme.font(baseTypesetting.fontStyle, size: 15))
                            .foregroundStyle(effectiveTextColor(for: baseTypesetting).opacity(0.7))
                            .multilineTextAlignment(.center)
                    }
                    Rectangle()
                        .fill(effectiveTextColor(for: baseTypesetting).opacity(0.2))
                        .frame(width: 36, height: 0.75)
                        .padding(.vertical, 8)
                    if !author.isEmpty {
                        Text(author)
                            .font(FolioTheme.font(baseTypesetting.fontStyle, size: 14))
                            .foregroundStyle(effectiveTextColor(for: baseTypesetting).opacity(0.8))
                    }
                    if !summary.isEmpty {
                        Text(summary)
                            .font(FolioTheme.font(baseTypesetting.fontStyle, size: 13))
                            .foregroundStyle(effectiveTextColor(for: baseTypesetting).opacity(0.6))
                            .multilineTextAlignment(.center)
                            .padding(.top, 18)
                            .padding(.horizontal, 16)
                    }
                    Spacer()
                }
                .padding(.horizontal, baseTypesetting.leadingMargin)
                .padding(.vertical, baseTypesetting.topMargin)
            }

        case let .frontMatter(_, title, textChunk, _, style):
            interiorPageContainer(style: style) {
                VStack(alignment: horizontalAlign(style.alignment), spacing: style.titleSpacing) {
                    if let title {
                        Text(title)
                            .font(FolioTheme.font(style.fontStyle, size: style.titleFontSize, weight: .medium))
                            .foregroundStyle(effectiveTextColor(for: style))
                    }
                    Text(textChunk)
                        .font(FolioTheme.font(style.fontStyle, size: style.fontSize))
                        .tracking(style.letterSpacing)
                        .lineSpacing(style.lineSpacing)
                        .foregroundStyle(effectiveTextColor(for: style))
                        .multilineTextAlignment(textAlign(style.alignment))
                        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: horizontalAlign(style.alignment), vertical: .top))
                    Spacer(minLength: 0)
                }
            }

        case let .tableOfContents(entries, style):
            interiorPageContainer(style: style) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(tocTitleLabel)
                        .font(FolioTheme.font(style.fontStyle, size: style.titleFontSize, weight: .medium))
                        .foregroundStyle(effectiveTextColor(for: style))
                        .padding(.bottom, 6)

                    ForEach(entries) { entry in
                        Button {
                            onSelectTOCEntry?(entry)
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                if entry.kind == .chapter, let num = entry.chapterNumber {
                                    Text(String(format: chapterFormat, num, entry.title))
                                        .font(FolioTheme.font(style.fontStyle, size: 16, weight: .medium))
                                        .foregroundStyle(effectiveTextColor(for: style))
                                } else {
                                    Text(entry.title)
                                        .font(FolioTheme.font(style.fontStyle, size: 14))
                                        .foregroundStyle(effectiveTextColor(for: style).opacity(0.8))
                                        .padding(.leading, CGFloat(entry.indentLevel) * 18)
                                }
                                Spacer()
                                Text("\(entry.displayPageNumber)")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(effectiveTextColor(for: style).opacity(0.5))
                            }
                            .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }

        case let .chapter(number, title, style):
            interiorPageContainer(style: style) {
                VStack(spacing: 14) {
                    Spacer()
                    Text(String(format: chapterFormat, number, title))
                        .font(FolioTheme.font(style.fontStyle, size: style.titleFontSize + 2, weight: .medium))
                        .foregroundStyle(effectiveTextColor(for: style))
                        .multilineTextAlignment(.center)
                    Rectangle()
                        .fill(effectiveTextColor(for: style).opacity(0.25))
                        .frame(width: 40, height: 0.75)
                    Spacer()
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }

        case let .poem(segments, style):
            interiorPageContainer(style: style) {
                VStack(alignment: horizontalAlign(style.alignment), spacing: 0) {
                    if segments.count == 1 && !segments[0].isContinuation {
                        if style.verticalPosition == .center {
                            Spacer(minLength: 0)
                        } else if style.verticalPosition == .upperThird {
                            Spacer(minLength: 0).frame(maxHeight: 48)
                        }
                    }

                    VStack(alignment: horizontalAlign(style.alignment), spacing: 32) {
                        ForEach(segments) { segment in
                            poemSegmentView(segment)
                        }
                    }

                    Spacer(minLength: 0)
                }
            }

        case let .imageInsert(title, imageData, style):
            interiorPageContainer(style: style) {
                VStack(spacing: 14) {
                    Spacer()
                    if let imageData, let uiImage = UIImage(data: imageData) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 440)
                    }
                    if !title.isEmpty {
                        Text(title)
                            .font(FolioTheme.font(style.fontStyle, size: 13))
                            .foregroundStyle(effectiveTextColor(for: style).opacity(0.7))
                            .multilineTextAlignment(.center)
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }

        case let .blankPage(style):
            effectivePaperColor(for: style)

        case let .backCover(title, author, note):
            ZStack {
                effectivePaperColor(for: baseTypesetting)
                VStack(spacing: 10) {
                    Spacer()
                    if !note.isEmpty {
                        Text(note)
                            .font(FolioTheme.font(baseTypesetting.fontStyle, size: 13))
                            .foregroundStyle(effectiveTextColor(for: baseTypesetting).opacity(0.6))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                            .padding(.bottom, 12)
                    }
                    Rectangle()
                        .fill(effectiveTextColor(for: baseTypesetting).opacity(0.18))
                        .frame(width: 28, height: 0.75)
                    if !title.isEmpty {
                        Text(title)
                            .font(FolioTheme.font(baseTypesetting.fontStyle, size: 14))
                            .foregroundStyle(effectiveTextColor(for: baseTypesetting).opacity(0.65))
                    }
                    if !author.isEmpty {
                        Text(author)
                            .font(FolioTheme.font(baseTypesetting.fontStyle, size: 12))
                            .foregroundStyle(effectiveTextColor(for: baseTypesetting).opacity(0.45))
                    }
                    Spacer()
                }
            }
        }
    }

    @ViewBuilder
    private func poemSegmentView(_ segment: PoemPageSegment) -> some View {
        let style = segment.style
        VStack(alignment: horizontalAlign(style.alignment), spacing: 0) {
            if let title = segment.title {
                Text(title)
                    .font(FolioTheme.font(style.fontStyle, size: style.titleFontSize, weight: .medium))
                    .foregroundStyle(effectiveTextColor(for: style))
                    .multilineTextAlignment(textAlign(style.alignment))
                    .padding(.bottom, segment.epigraph == nil ? style.titleSpacing : 10)
            }

            if let epigraph = segment.epigraph {
                Text(epigraph)
                    .font(FolioTheme.font(style.fontStyle, size: max(12, style.fontSize - 3)))
                    .italic()
                    .foregroundStyle(effectiveTextColor(for: style).opacity(0.7))
                    .multilineTextAlignment(textAlign(style.alignment))
                    .padding(.bottom, style.titleSpacing)
            }

            Text(segment.bodyChunk)
                .font(FolioTheme.font(style.fontStyle, size: style.fontSize))
                .tracking(style.letterSpacing)
                .lineSpacing(style.lineSpacing)
                .foregroundStyle(effectiveTextColor(for: style))
                .multilineTextAlignment(textAlign(style.alignment))
                .frame(maxWidth: .infinity, alignment: Alignment(horizontal: horizontalAlign(style.alignment), vertical: .top))

            if let footer = segment.footer {
                Text(footer)
                    .font(FolioTheme.font(style.fontStyle, size: max(11, style.fontSize - 5)))
                    .foregroundStyle(effectiveTextColor(for: style).opacity(0.55))
                    .padding(.top, 18)
            }
        }
    }

    private func interiorPageContainer<Content: View>(
        style: TypesettingStyle,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ZStack {
            effectivePaperColor(for: style)

            VStack(spacing: 0) {
                if style.showPageNumbers && style.pageNumberPosition == .topTrailing, let num = page.pageNumber {
                    HStack {
                        Spacer()
                        pageNumberLabel(num, style: style)
                    }
                    .padding(.bottom, 10)
                }

                content()

                if style.showPageNumbers && style.pageNumberPosition != .topTrailing, let num = page.pageNumber {
                    HStack {
                        if style.pageNumberPosition == .bottomCenter || style.pageNumberPosition == .bottomTrailing {
                            Spacer()
                        }
                        pageNumberLabel(num, style: style)
                        if style.pageNumberPosition == .bottomCenter {
                            Spacer()
                        }
                    }
                    .padding(.top, 10)
                }
            }
            .padding(.top, style.topMargin)
            .padding(.bottom, style.bottomMargin)
            .padding(.leading, style.leadingMargin)
            .padding(.trailing, style.trailingMargin)
        }
    }

    private func pageNumberLabel(_ number: Int, style: TypesettingStyle) -> some View {
        Text(style.pageNumberStyle.format(number))
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(effectiveTextColor(for: style).opacity(0.45))
    }
}
