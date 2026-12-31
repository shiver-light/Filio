import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Literary color palette and typography helpers for Folio.
public enum FolioTheme {
    // MARK: - Colors

    public static func paperBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#161614") : Color(hex: "#F8F6F1")
    }

    public static func surfaceSecondary(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#1F1E1B") : Color(hex: "#EEE8DE")
    }

    public static func inkPrimary(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#EAE6DF") : Color(hex: "#292722")
    }

    public static func inkSecondary(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#AEA89D") : Color(hex: "#77746C")
    }

    public static func inkTertiary(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#7D786E") : Color(hex: "#A39E93")
    }

    public static func accentLiterary(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#C29B75") : Color(hex: "#765D46")
    }

    public static func hairline(for scheme: ColorScheme) -> Color {
        scheme == .dark ? inkTertiary(for: scheme).opacity(0.28) : Color(hex: "#E4DFD5")
    }

    // MARK: - Typography

    /// Resolves a `FolioFontStyle` to a SwiftUI `Font` with graceful system fallback.
    public static func font(
        _ style: FolioFontStyle,
        size: CGFloat,
        weight: Font.Weight = .regular
    ) -> Font {
        switch style {
        case .songti:
            if let name = firstAvailableFont(candidates: ["Songti SC", "STSongti-SC-Regular", "Songti TC"]) {
                return .custom(name, size: size)
            }
            return .system(size: size, weight: weight, design: .serif)
        case .heiti:
            if let name = firstAvailableFont(candidates: ["PingFangSC-Regular", "PingFang SC", "Heiti SC"]) {
                return .custom(name, size: size)
            }
            return .system(size: size, weight: weight, design: .default)
        case .kaiti:
            if let name = firstAvailableFont(candidates: ["Kaiti SC", "STKaitiSC-Regular", "DFKaiShu-SB-Estd-BF"]) {
                return .custom(name, size: size)
            }
            return .system(size: size, weight: weight, design: .serif)
        case .systemSerif:
            return .system(size: size, weight: weight, design: .serif)
        case .systemSans:
            return .system(size: size, weight: weight, design: .default)
        }
    }

    /// Returns the first installed font name from `candidates`, or nil if none exist.
    public static func firstAvailableFont(candidates: [String]) -> String? {
        #if canImport(UIKit)
        for name in candidates where UIFont(name: name, size: 16) != nil {
            return name
        }
        return nil
        #elseif canImport(AppKit)
        for name in candidates where NSFont(name: name, size: 16) != nil {
            return name
        }
        return nil
        #else
        return nil
        #endif
    }
}

public extension Color {
    /// Initializes a SwiftUI Color from a `#RRGGBB` or `RRGGBB` hex string.
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (250, 248, 244)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}
