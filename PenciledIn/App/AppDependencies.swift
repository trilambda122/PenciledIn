import Foundation
import PenciledInCore
import SwiftData

/// The services and view models the app runs on, built once at launch and
/// handed to the views. Nothing reaches for a global.
@MainActor
final class AppDependencies {
    let modelContainer: ModelContainer
    let store: SwiftDataWatchlistStore
    let catalog: any TitleCatalog
    let watchlistViewModel: WatchlistViewModel
    let discoverViewModel: DiscoverViewModel
    let searchViewModel: SearchViewModel

    init(
        modelContainer: ModelContainer,
        catalog: any TitleCatalog,
        recentSearches: any RecentSearchStore
    ) {
        self.modelContainer = modelContainer
        self.catalog = catalog
        self.store = SwiftDataWatchlistStore(modelContext: modelContainer.mainContext)
        self.watchlistViewModel = WatchlistViewModel(store: store, catalog: catalog)
        self.discoverViewModel = DiscoverViewModel(store: store, catalog: catalog)
        self.searchViewModel = SearchViewModel(
            store: store, catalog: catalog, recents: recentSearches)
    }

    /// The dependencies for this launch of the app.
    ///
    /// A normal launch stores the watchlist in iCloud and talks to TMDB. A
    /// test run keeps its data in memory with CloudKit off and never uses the
    /// network, so it cannot read or change the real watchlist.
    static func forLaunch() -> AppDependencies {
        let arguments = ProcessInfo.processInfo.arguments
        let isUITest = arguments.contains(LaunchArgument.uiTesting)
        let isHostingUnitTests =
            ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

        guard isUITest || isHostingUnitTests else {
            return AppDependencies(
                modelContainer: makeContainer(.cloudKit),
                catalog: liveCatalog(),
                // Recent searches stay on this Apple TV; they are not synced.
                recentSearches: UserDefaultsRecentSearchStore()
            )
        }

        #if DEBUG
            let dependencies = AppDependencies(
                modelContainer: makeContainer(.inMemory),
                catalog: SampleTitleCatalog(includePosters: false),
                recentSearches: InMemoryRecentSearchStore(SampleData.recentSearches)
            )
            if arguments.contains(LaunchArgument.seedWatchlist) {
                SampleData.seed(dependencies.modelContainer, includePosters: false)
            }
            return dependencies
        #else
            return AppDependencies(
                modelContainer: makeContainer(.inMemory),
                catalog: UnconfiguredTitleCatalog(),
                recentSearches: InMemoryRecentSearchStore()
            )
        #endif
    }

    /// The TMDB catalog, or a stand-in that reports an error on every call when
    /// the build carries no key. See `Config/Secrets.example.xcconfig`.
    private static func liveCatalog() -> any TitleCatalog {
        guard let credentials = try? APICredentials(bundle: .main) else {
            return UnconfiguredTitleCatalog()
        }
        return TMDBTitleCatalog(readToken: credentials.tmdbReadToken)
    }

    private static func makeContainer(_ storage: PenciledInSchema.Storage) -> ModelContainer {
        do {
            return try PenciledInSchema.makeContainer(storage: storage)
        } catch {
            fatalError("Could not create the model container: \(error)")
        }
    }
}

/// Launch arguments the UI tests pass.
nonisolated enum LaunchArgument {
    /// Keep data in memory and stay off the network.
    static let uiTesting = "-ui-testing"
    /// Start with the sample watchlist instead of an empty one.
    static let seedWatchlist = "-seed-watchlist"
}
