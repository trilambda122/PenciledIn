import PenciledInCore
import SwiftUI

/// The system tab bar with the app's four top-level screens.
struct RootView: View {
    let dependencies: AppDependencies

    var body: some View {
        // Text-only tabs, as in the mockups.
        TabView {
            Tab {
                WatchlistScreen(viewModel: dependencies.watchlistViewModel)
            } label: {
                Text("Watchlist")
            }
            Tab {
                PlaceholderScreen(title: "Discover")
            } label: {
                Text("Discover")
            }
            Tab {
                PlaceholderScreen(title: "Search")
            } label: {
                Text("Search")
            }
            Tab {
                PlaceholderScreen(title: "Settings")
            } label: {
                Text("Settings")
            }
        }
    }
}

/// Stands in for a screen that has not been built yet.
struct PlaceholderScreen: View {
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            PencilHeading(title)
            Text("This screen is not built yet.")
                .font(.bodyText)
                .foregroundStyle(Palette.textSecondary)
        }
        .padding(.horizontal, 82)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.background.ignoresSafeArea())
    }
}
