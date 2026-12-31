import SwiftUI
import FolioCore

/// Unified literary book cover renderer shared across Bookshelf, Cover Editor, Reader, and PDF Export.
public struct BookCoverView: View {
    public let title: String
    public let subtitle: String
    public let authorName: String
    public let coverStyle: CoverStyle
    public var untitledLabel: String = "无题"

    public init(
        title: String,
        subtitle: String,
        authorName: String,
        coverStyle: CoverStyle,
        untitledLabel: String = "无题"
    ) {
        self.title = title
        self.subtitle = subtitle
        self.authorName = authorName
        self.coverStyle = coverStyle
        self.untitledLabel = untitledLabel
    }

    private var bgColor: Color { Color(hex: coverStyle.backgroundColorHex) }
    private var accentColor: Color { Color(hex: coverStyle.accentColorHex) }
    private var textColor: Color { Color(hex: coverStyle.textColorHex) }

    private var horizontalAlignment: HorizontalAlignment {
        switch coverStyle.textAlignment {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    private var textAlignment: TextAlignment {
        switch coverStyle.textAlignment {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    public var body: some View {
        GeometryReader { geo in
            let scale = max(0.35, geo.size.width / 260.0)
            ZStack {
                bgColor

                // Optional cover image (cropped & scaled)
                if let data = coverStyle.imageData, let uiImage = UIImage(data: data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .scaleEffect(coverStyle.imageCropScale)
                        .offset(
                            x: coverStyle.imageCropOffsetX * scale,
                            y: coverStyle.imageCropOffsetY * scale
                        )
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .saturation(coverStyle.template == .monochromePhoto ? 0 : 1)
                        .overlay(
                            coverStyle.template == .monochromePhoto
                            ? Color.black.opacity(0.34)
                            : Color.black.opacity(0.14)
                        )
                }

                // Template-specific structural framing
                templateDecoration(size: geo.size, scale: scale)

                // Spine crease on left edge
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(textColor.opacity(0.09))
                        .frame(width: max(0.75, 1 * scale))
                        .padding(.leading, 10 * scale)
                    Spacer()
                }

                // Title / Subtitle / Author block
                titleBlock(scale: scale)
                    .padding(.horizontal, (coverStyle.template == .solidBinding ? 28 : 24) * scale)
                    .padding(.vertical, 28 * scale)
                    .padding(.leading, coverStyle.template == .solidBinding ? 18 * scale : 0)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .aspectRatio(3.0 / 4.2, contentMode: .fit)
    }

    @ViewBuilder
    private func templateDecoration(size: CGSize, scale: CGFloat) -> some View {
        switch coverStyle.template {
        case .minimalPaper:
            RoundedRectangle(cornerRadius: 1)
                .strokeBorder(textColor.opacity(0.12), lineWidth: max(0.5, 0.75 * scale))
                .padding(14 * scale)

        case .classicCloth:
            ZStack {
                Rectangle()
                    .strokeBorder(accentColor.opacity(0.55), lineWidth: max(0.75, 1 * scale))
                    .padding(14 * scale)
                Rectangle()
                    .strokeBorder(accentColor.opacity(0.28), lineWidth: max(0.5, 0.5 * scale))
                    .padding(18 * scale)
            }

        case .modernTypography:
            HStack(spacing: 0) {
                Rectangle()
                    .fill(accentColor)
                    .frame(width: max(2, 3 * scale))
                    .padding(.leading, 18 * scale)
                    .padding(.vertical, 28 * scale)
                Spacer()
            }

        case .monochromePhoto:
            Rectangle()
                .strokeBorder(Color.white.opacity(0.22), lineWidth: max(0.5, 0.75 * scale))
                .padding(12 * scale)

        case .traditionalLiterary:
            ZStack {
                Rectangle()
                    .strokeBorder(textColor.opacity(0.45), lineWidth: max(1, 1.4 * scale))
                    .padding(14 * scale)
                Rectangle()
                    .strokeBorder(textColor.opacity(0.25), lineWidth: max(0.5, 0.6 * scale))
                    .padding(17 * scale)
            }

        case .solidBinding:
            HStack(spacing: 0) {
                Rectangle()
                    .fill(accentColor)
                    .frame(width: size.width * 0.13)
                Spacer()
            }
        }
    }

    @ViewBuilder
    private func titleBlock(scale: CGFloat) -> some View {
        let displayTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? untitledLabel : title

        if coverStyle.template == .traditionalLiterary {
            // Traditional vertical literary column layout (top-right to bottom)
            HStack(alignment: .top, spacing: 14 * scale) {
                Spacer()
                if !authorName.isEmpty {
                    VStack(spacing: 2 * scale) {
                        ForEach(Array(authorName.prefix(8).enumerated()), id: \.offset) { _, ch in
                            Text(String(ch))
                                .font(FolioTheme.font(coverStyle.fontStyle, size: coverStyle.authorFontSize * scale))
                                .foregroundStyle(textColor.opacity(0.8))
                        }
                    }
                    .padding(.top, 26 * scale)
                }

                VStack(spacing: 3 * scale) {
                    RoundedRectangle(cornerRadius: 1.5 * scale)
                        .fill(accentColor)
                        .frame(width: 10 * scale, height: 10 * scale)
                        .padding(.bottom, 6 * scale)

                    ForEach(Array(displayTitle.prefix(10).enumerated()), id: \.offset) { _, ch in
                        Text(String(ch))
                            .font(FolioTheme.font(coverStyle.fontStyle, size: coverStyle.titleFontSize * 0.9 * scale, weight: .medium))
                            .foregroundStyle(textColor)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        } else {
            VStack(alignment: horizontalAlignment, spacing: 8 * scale) {
                if coverStyle.verticalPosition == .center || coverStyle.verticalPosition == .bottom {
                    Spacer(minLength: 0)
                }

                Text(displayTitle)
                    .font(FolioTheme.font(coverStyle.fontStyle, size: coverStyle.titleFontSize * scale, weight: .medium))
                    .tracking(coverStyle.letterSpacing * scale)
                    .foregroundStyle(textColor)
                    .multilineTextAlignment(textAlignment)
                    .lineLimit(4)

                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(FolioTheme.font(coverStyle.fontStyle, size: coverStyle.subtitleFontSize * scale))
                        .tracking(coverStyle.letterSpacing * 0.5 * scale)
                        .foregroundStyle(textColor.opacity(0.74))
                        .multilineTextAlignment(textAlignment)
                        .lineLimit(2)
                }

                if coverStyle.template == .classicCloth {
                    Rectangle()
                        .fill(accentColor.opacity(0.6))
                        .frame(width: 32 * scale, height: max(0.75, 1 * scale))
                        .padding(.vertical, 4 * scale)
                }

                if !authorName.isEmpty {
                    Text(authorName)
                        .font(FolioTheme.font(coverStyle.fontStyle, size: coverStyle.authorFontSize * scale))
                        .tracking(coverStyle.letterSpacing * 0.4 * scale)
                        .foregroundStyle(textColor.opacity(0.82))
                        .multilineTextAlignment(textAlignment)
                        .padding(.top, 6 * scale)
                }

                if coverStyle.verticalPosition == .top || coverStyle.verticalPosition == .center {
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: Alignment(horizontal: horizontalAlignment, vertical: .center))
        }
    }
}
