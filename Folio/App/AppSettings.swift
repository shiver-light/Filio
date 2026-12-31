import Foundation
import SwiftUI
import FolioCore

/// Runtime app preferences synchronized with `AuthorProfile` in SwiftData.
@MainActor
@Observable
final class AppSettings {
    var language: AppLanguage = .system
    var appearance: AppAppearance = .system
    var defaultFontStyle: FolioFontStyle = .songti
    var promptCreationEnabled: Bool = false
    var serverBaseURLString: String = "https://folio-api.shiverlight.cn"

    func makePublicationService() -> HTTPPublicationService {
        let url = URL(string: serverBaseURLString) ?? URL(string: "https://folio-api.shiverlight.cn")!
        return HTTPPublicationService(baseURL: url)
    }

    var colorSchemeOverride: ColorScheme? {
        switch appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var localeOverride: Locale {
        switch language {
        case .system: return .autoupdatingCurrent
        case .zhHans: return Locale(identifier: "zh-Hans")
        case .en: return Locale(identifier: "en")
        }
    }

    func sync(from profile: AuthorProfile) {
        language = profile.preferredLanguage
        appearance = profile.preferredAppearance
        defaultFontStyle = profile.defaultFontStyle
        promptCreationEnabled = profile.promptCreationEnabled
    }

    func localized(_ key: String) -> String {
        let bundle: Bundle
        switch language {
        case .system:
            bundle = .main
        case .zhHans, .en:
            if let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj"),
               let langBundle = Bundle(path: path) {
                bundle = langBundle
            } else {
                bundle = .main
            }
        }
        return NSLocalizedString(key, tableName: nil, bundle: bundle, value: key, comment: "")
    }

    func localizedFormat(_ key: String, _ args: CVarArg...) -> String {
        let format = localized(key)
        return String(format: format, arguments: args)
    }
}
