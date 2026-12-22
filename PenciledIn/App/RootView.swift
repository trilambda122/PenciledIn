import PenciledInCore
import SwiftUI

/// The app's four top-level screens.
enum AppTab: Hashable {
    case watchlist
    case discover
    case search
    case settings
}

/// The system tab bar with the app's four top-level screens.
struct RootView: View {
    let dependencies: AppDependencies

    @State private var selection: AppTab
    /// The title whose Detail screen is open, if one is.
    @State private var detailTitle: TitleSummary?

    /// - Parameter tab: The tab shown first. Previews use it to show a screen
    ///   under the tab bar.
    init(dependencies: AppDependencies, tab: AppTab = .watchlist) {
        self.dependencies = dependencies
        self._selection = State(initialValue: tab)
    }

    var body: some View {
        // Text-only tabs, as in the mockups.
        TabView(selection: $selection) {
            Tab(value: AppTab.watchlist) {
                WatchlistScreen(viewModel: dependencies.watchlistViewModel)
            } label: {
                Text("Watchlist")
            }
            Tab(value: AppTab.discover) {
                DiscoverScreen(viewModel: dependencies.discoverViewModel)
            } label: {
                Text("Discover")
            }
            Tab(value: AppTab.search) {
                SearchScreen(viewModel: dependencies.searchViewModel)
            } label: {
                Text("Search")
            }
            Tab(value: AppTab.settings) {
                SettingsScreen(viewModel: dependencies.settingsViewModel)
            } label: {
                Text("Settings")
            }
        }
        .environment(\.openDetail, OpenDetailAction { detailTitle = $0 })
        // Detail covers the tab bar, as in the mockup. Menu returns.
        .fullScreenCover(item: $detailTitle) { title in
            DetailScreen(viewModel: dependencies.makeDetailViewModel(for: title))
        }
    }
}

/// Opens a title's Detail screen. Screens read it from the environment and
/// call it; `RootView` presents the screen.
struct OpenDetailAction {
    private let action: (TitleSummary) -> Void

    init(_ action: @escaping (TitleSummary) -> Void = { _ in }) {
        self.action = action
    }

    func callAsFunction(_ title: TitleSummary) {
        action(title)
    }
}

extension EnvironmentValues {
    @Entry var openDetail = OpenDetailAction()
}
