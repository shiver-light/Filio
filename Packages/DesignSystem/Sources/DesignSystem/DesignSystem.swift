import SwiftUI
import FolioCore

/// Unified spacing scale for Folio's minimalist literary layout.
public enum FolioSpacing {
    public static let xxs: CGFloat = 4
    public static let xs: CGFloat = 8
    public static let sm: CGFloat = 12
    public static let md: CGFloat = 16
    public static let lg: CGFloat = 20
    public static let xl: CGFloat = 24
    public static let xxl: CGFloat = 32
}

/// Unified restrained corner radii (avoiding heavy rounded cards).
public enum FolioRadius {
    public static let bookCover: CGFloat = 2
    public static let badge: CGFloat = 3
    public static let input: CGFloat = 6
}

/// Unified semantic colors adapting to Light and Dark mode.
public enum FolioColors {
    public static func paper(_ scheme: ColorScheme) -> Color {
        FolioTheme.paperBackground(for: scheme)
    }

    public static func surface(_ scheme: ColorScheme) -> Color {
        FolioTheme.surfaceSecondary(for: scheme)
    }

    public static func inkPrimary(_ scheme: ColorScheme) -> Color {
        FolioTheme.inkPrimary(for: scheme)
    }

    public static func inkSecondary(_ scheme: ColorScheme) -> Color {
        FolioTheme.inkSecondary(for: scheme)
    }

    public static func inkTertiary(_ scheme: ColorScheme) -> Color {
        FolioTheme.inkTertiary(for: scheme)
    }

    public static func accent(_ scheme: ColorScheme) -> Color {
        FolioTheme.accentLiterary(for: scheme)
    }

    public static func hairline(_ scheme: ColorScheme) -> Color {
        FolioTheme.hairline(for: scheme)
    }

    public static func searchBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#252420") : Color(hex: "#EEEAE3")
    }

    public static func statusDot(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#B59C82") : Color(hex: "#A08A70")
    }
}

/// Primary filled pill button matching the Demo's `.action` style.
public struct FolioPrimaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    public var isSecondary: Bool

    public init(isSecondary: Bool = false) {
        self.isSecondary = isSecondary
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(isSecondary ? FolioColors.accent(colorScheme) : Color.white)
            .padding(.horizontal, 15)
            .frame(minHeight: 42)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSecondary ? FolioColors.surface(colorScheme) : FolioColors.accent(colorScheme))
            )
            .opacity(configuration.isPressed ? 0.82 : 1.0)
    }
}

/// Thin 0.5pt literary divider.
public struct FolioHairline: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        Rectangle()
            .fill(FolioColors.hairline(colorScheme))
            .frame(height: 0.5)
    }
}

/// Minimalist literary empty-state view with optional next-step action.
public struct FolioEmptyStateView: View {
    @Environment(\.colorScheme) private var colorScheme

    public let systemImage: String
    public let title: String
    public let subtitle: String
    public var actionTitle: String?
    public var action: (() -> Void)?

    public init(
        systemImage: String,
        title: String,
        subtitle: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.systemImage = systemImage
        self.title = title
        self.subtitle = subtitle
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: FolioSpacing.sm) {
            Spacer()
            Image(systemName: systemImage)
                .font(.system(size: 28, weight: .ultraLight))
                .foregroundStyle(FolioColors.inkTertiary(colorScheme))
            Text(title)
                .font(FolioTheme.font(.songti, size: 18))
                .foregroundStyle(FolioColors.inkPrimary(colorScheme))
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(FolioColors.inkSecondary(colorScheme))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(FolioPrimaryButtonStyle())
                    .padding(.top, FolioSpacing.xs)
            }
            Spacer()
        }
    }
}

/// Clean underline-style segmented tab bar used in Bookshelf, Manuscripts, and Collection Detail.
public struct FolioSegmentedBar<Item: Identifiable & Hashable>: View {
    @Environment(\.colorScheme) private var colorScheme

    public let items: [Item]
    @Binding public var selection: Item
    public let titleProvider: (Item) -> String

    public init(
        items: [Item],
        selection: Binding<Item>,
        titleProvider: @escaping (Item) -> String
    ) {
        self.items = items
        self._selection = selection
        self.titleProvider = titleProvider
    }

    public var body: some View {
        HStack(spacing: FolioSpacing.xl) {
            ForEach(items) { item in
                let isSelected = selection == item
                Button {
                    selection = item
                } label: {
                    VStack(spacing: 6) {
                        Text(titleProvider(item))
                            .font(FolioTheme.font(.systemSans, size: 15, weight: isSelected ? .medium : .regular))
                            .foregroundStyle(isSelected ? FolioColors.inkPrimary(colorScheme) : FolioColors.inkSecondary(colorScheme))
                        Rectangle()
                            .fill(isSelected ? FolioColors.accent(colorScheme) : .clear)
                            .frame(height: 1.5)
                    }
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }
}
