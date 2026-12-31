import Foundation
import SwiftData

@Model
public final class AuthorProfile {
    public var id: UUID = UUID()
    public var penName: String = ""
    public var bio: String = ""
    public var defaultFontStyleRaw: String = FolioFontStyle.songti.rawValue
    public var defaultTypesettingData: Data?
    public var preferredLanguageRaw: String = AppLanguage.system.rawValue
    public var preferredAppearanceRaw: String = AppAppearance.system.rawValue
    public var promptCreationEnabled: Bool = false
    public var updatedAt: Date = Date()

    public init(
        id: UUID = UUID(),
        penName: String = "",
        bio: String = "",
        defaultFontStyle: FolioFontStyle = .songti,
        defaultTypesetting: TypesettingStyle = .default,
        preferredLanguage: AppLanguage = .system,
        preferredAppearance: AppAppearance = .system,
        promptCreationEnabled: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.penName = penName
        self.bio = bio
        self.defaultFontStyleRaw = defaultFontStyle.rawValue
        self.defaultTypesettingData = try? JSONEncoder().encode(defaultTypesetting)
        self.preferredLanguageRaw = preferredLanguage.rawValue
        self.preferredAppearanceRaw = preferredAppearance.rawValue
        self.promptCreationEnabled = promptCreationEnabled
        self.updatedAt = updatedAt
    }

    public var defaultFontStyle: FolioFontStyle {
        get { FolioFontStyle(rawValue: defaultFontStyleRaw) ?? .songti }
        set {
            defaultFontStyleRaw = newValue.rawValue
            updatedAt = Date()
        }
    }

    public var defaultTypesetting: TypesettingStyle {
        get {
            guard let data = defaultTypesettingData,
                  let decoded = try? JSONDecoder().decode(TypesettingStyle.self, from: data) else {
                return .default
            }
            return decoded
        }
        set {
            defaultTypesettingData = try? JSONEncoder().encode(newValue)
            updatedAt = Date()
        }
    }

    public var preferredLanguage: AppLanguage {
        get { AppLanguage(rawValue: preferredLanguageRaw) ?? .system }
        set {
            preferredLanguageRaw = newValue.rawValue
            updatedAt = Date()
        }
    }

    public var preferredAppearance: AppAppearance {
        get { AppAppearance(rawValue: preferredAppearanceRaw) ?? .system }
        set {
            preferredAppearanceRaw = newValue.rawValue
            updatedAt = Date()
        }
    }
}
