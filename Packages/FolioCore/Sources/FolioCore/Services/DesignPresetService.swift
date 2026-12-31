import Foundation
import SwiftData

/// Persists reusable `DesignPreset` configurations locally so users can apply favorite bindings across collections.
public enum DesignPresetService {
    private static let storageKey = "folio.design_presets.v1"

    public static func loadPresets(userDefaults: UserDefaults = .standard) -> [DesignPreset] {
        guard let data = userDefaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([DesignPreset].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.createdAt > $1.createdAt }
    }

    @discardableResult
    public static func savePreset(
        name: String,
        coverStyle: CoverStyle,
        typesettingStyle: TypesettingStyle,
        userDefaults: UserDefaults = .standard
    ) -> DesignPreset {
        var presets = loadPresets(userDefaults: userDefaults)
        let preset = DesignPreset(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            coverStyle: coverStyle,
            typesettingStyle: typesettingStyle
        )
        presets.insert(preset, at: 0)
        if let data = try? JSONEncoder().encode(presets) {
            userDefaults.set(data, forKey: storageKey)
        }
        return preset
    }

    public static func deletePreset(id: UUID, userDefaults: UserDefaults = .standard) {
        var presets = loadPresets(userDefaults: userDefaults)
        presets.removeAll { $0.id == id }
        if let data = try? JSONEncoder().encode(presets) {
            userDefaults.set(data, forKey: storageKey)
        }
    }

    @MainActor
    public static func applyPreset(
        _ preset: DesignPreset,
        to collection: Collection,
        in context: ModelContext
    ) {
        collection.coverStyle = preset.coverStyle
        collection.typesettingStyle = preset.typesettingStyle
        collection.updatedAt = Date()
        try? context.save()
    }
}
