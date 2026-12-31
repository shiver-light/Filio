import SwiftUI
import FolioCore

enum RootTab: Hashable {
    case bookshelf
    case manuscripts
    case profile
}

struct RootTabView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: RootTab = .manuscripts

    var body: some View {
        TabView(selection: $selectedTab) {
            BookshelfView()
                .tabItem {
                    Label(settings.localized("tab.bookshelf"), systemImage: "books.vertical")
                }
                .tag(RootTab.bookshelf)

            ManuscriptsView()
                .tabItem {
                    Label(settings.localized("tab.manuscripts"), systemImage: "doc.text")
                }
                .tag(RootTab.manuscripts)

            ProfileView()
                .tabItem {
                    Label(settings.localized("tab.profile"), systemImage: "person")
                }
                .tag(RootTab.profile)
        }
        .tint(FolioTheme.accentLiterary(for: colorScheme))
    }
}
