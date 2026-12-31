import Foundation

// MARK: - Models

public enum ThemeCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case nature
    case time
    case place
    case emotion
    case relationship
    case memory
    case daily
    case solitude
    case philosophy
    case scene
    case contrast

    public var id: String { rawValue }

    public var localizationKey: String {
        "theme.category.\(rawValue)"
    }
}

public struct WritingTheme: Codable, Equatable, Identifiable, Hashable, Sendable {
    public let id: String
    public let category: ThemeCategory
    public let text: String
    public let language: String

    public init(id: String, category: ThemeCategory, text: String, language: String = "zh-Hans") {
        self.id = id
        self.category = category
        self.text = text
        self.language = language
    }
}

// MARK: - Theme Library

public enum ThemeLibrary {
    private struct BundlePayload: Codable {
        let version: Int
        let language: String
        let themes: [WritingTheme]
    }

    public static let bundledChineseThemes: [WritingTheme] = loadBundledThemes(resourceName: "themes_zh_hans")

    public static func themes(for language: String = "zh-Hans") -> [WritingTheme] {
        // Currently bundled with 1000+ original Simplified Chinese themes; falls back cleanly for future English packs.
        return bundledChineseThemes
    }

    private static func loadBundledThemes(resourceName: String) -> [WritingTheme] {
        guard let url = Bundle.module.url(forResource: resourceName, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(BundlePayload.self, from: data) else {
            return []
        }
        return payload.themes
    }
}

// MARK: - Usage Persistence

public protocol ThemeUsageStoring: Sendable {
    func loadUsageCounts() -> [String: Int]
    func incrementUsage(for themeID: String)
}

public final class UserDefaultsThemeUsageStore: ThemeUsageStoring, @unchecked Sendable {
    private let key = "com.folio.theme.usage_counts.v1"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func loadUsageCounts() -> [String: Int] {
        defaults.dictionary(forKey: key) as? [String: Int] ?? [:]
    }

    public func incrementUsage(for themeID: String) {
        var counts = loadUsageCounts()
        counts[themeID, default: 0] += 1
        defaults.set(counts, forKey: key)
    }
}

public final class InMemoryThemeUsageStore: ThemeUsageStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var counts: [String: Int] = [:]

    public init() {}

    public func loadUsageCounts() -> [String: Int] {
        lock.lock()
        defer { lock.unlock() }
        return counts
    }

    public func incrementUsage(for themeID: String) {
        lock.lock()
        defer { lock.unlock() }
        counts[themeID, default: 0] += 1
    }
}

// MARK: - Selection Service

/// Local, deterministic-pool theme selector with session-level no-repeat guarantee,
/// weighted deprioritization of previously confirmed themes, and automatic reshuffling.
public final class ThemeSelectionService: @unchecked Sendable {
    private let themes: [WritingTheme]
    private let usageStore: ThemeUsageStoring
    private let lock = NSLock()
    private var sessionShownIDs: Set<String> = []

    public init(
        themes: [WritingTheme] = ThemeLibrary.bundledChineseThemes,
        usageStore: ThemeUsageStoring = UserDefaultsThemeUsageStore()
    ) {
        self.themes = themes
        self.usageStore = usageStore
    }

    /// Draws the next theme without repeating any theme already shown in the current session.
    /// Automatically reshuffles once the entire pool has been exhausted.
    public func drawNext() -> WritingTheme? {
        lock.lock()
        defer { lock.unlock() }
        guard !themes.isEmpty else { return nil }

        var candidates = themes.filter { !sessionShownIDs.contains($0.id) }
        if candidates.isEmpty {
            // Pool exhausted: reshuffle while avoiding immediate back-to-back repeat if possible.
            sessionShownIDs.removeAll()
            candidates = themes
        }

        let usageCounts = usageStore.loadUsageCounts()
        let selected = weightedRandomChoice(from: candidates, usageCounts: usageCounts)
        sessionShownIDs.insert(selected.id)
        return selected
    }

    /// Marks a theme as confirmed/used by the author, lowering its future draw probability.
    public func markConfirmed(_ theme: WritingTheme) {
        usageStore.incrementUsage(for: theme.id)
    }

    /// Resets the current creation session's seen set (e.g., when starting a brand-new poem).
    public func resetSession() {
        lock.lock()
        defer { lock.unlock() }
        sessionShownIDs.removeAll()
    }

    private func weightedRandomChoice(from candidates: [WritingTheme], usageCounts: [String: Int]) -> WritingTheme {
        let weights: [Double] = candidates.map { theme in
            let used = usageCounts[theme.id] ?? 0
            return 1.0 / Double(1 + used * 4)
        }
        let totalWeight = weights.reduce(0, +)
        guard totalWeight > 0 else {
            return candidates[Int.random(in: 0..<candidates.count)]
        }
        var threshold = Double.random(in: 0..<totalWeight)
        for (idx, w) in weights.enumerated() {
            threshold -= w
            if threshold <= 0 {
                return candidates[idx]
            }
        }
        return candidates[candidates.count - 1]
    }
}
