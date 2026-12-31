import SwiftUI
import SwiftData
import FolioCore

@main
struct FolioApp: App {
    private let modelContainer: ModelContainer
    @State private var appSettings = AppSettings()

    init() {
        do {
            self.modelContainer = try FolioModelContainer.makeContainer(inMemory: false)
        } catch {
            fatalError("Failed to initialize SwiftData ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(appSettings)
                .preferredColorScheme(appSettings.colorSchemeOverride)
                .environment(\.locale, appSettings.localeOverride)
                .task {
                    let profile = FolioModelContainer.ensureAuthorProfile(in: modelContainer.mainContext)
                    appSettings.sync(from: profile)
                    PDFExportService.cleanupTemporaryExports()
                }
        }
        .modelContainer(modelContainer)
    }
}
