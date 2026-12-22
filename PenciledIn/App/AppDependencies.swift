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
    let scoreBoard: ScoreBoard
    let watchlistViewModel: WatchlistViewModel
    let discoverViewModel: DiscoverViewModel
    let searchViewModel: SearchViewModel
    let settingsViewModel: SettingsViewModel
    let syncStatus: SyncStatus
    /// Kept alive for as long as the app runs. `nil` when nothing syncs.
    private let syncObserver: CloudSyncObserver?
    /// Where a title can be watched, for the Detail screen's "Watch on" button.
    let streamingLinks: any StreamingLinkProvider
    /// Opens a title in a streaming app, through the link allow-list.
    let watchLinkLauncher: WatchLinkLauncher

    init(
        modelContainer: ModelContainer,
        catalog: any TitleCatalog,
        recentSearches: any RecentSearchStore,
        scores: any TitleScoreSource,
        streamingLinks: any StreamingLinkProvider,
        linkOpener: any LinkOpener,
        cloudAccount: any CloudAccountChecker,
        observesSync: Bool = false
    ) {
        self.modelContainer = modelContainer
        self.catalog = catalog
        self.streamingLinks = streamingLinks
        self.watchLinkLauncher = WatchLinkLauncher(opener: linkOpener)
        self.store = SwiftDataWatchlistStore(modelContext: modelContainer.mainContext)
        // One board, so scores fetched on one screen are known on the others.
        let scoreBoard = ScoreBoard(source: scores)
        self.scoreBoard = scoreBoard
        self.watchlistViewModel = WatchlistViewModel(
            store: store, catalog: catalog, scoreBoard: scoreBoard)
        self.discoverViewModel = DiscoverViewModel(
            store: store, catalog: catalog, scoreBoard: scoreBoard)
        self.searchViewModel = SearchViewModel(
            store: store, catalog: catalog, recents: recentSearches, scoreBoard: scoreBoard)
        let syncStatus = SyncStatus(checker: cloudAccount)
        self.syncStatus = syncStatus
        self.syncObserver = observesSync ? CloudSyncObserver(recordingTo: syncStatus) : nil
        self.settingsViewModel = SettingsViewModel(
            store: store, syncStatus: syncStatus,
            version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
                as? String)
    }

    /// The view model for one title's Detail screen. Each opening gets its
    /// own.
    func makeDetailViewModel(for title: TitleSummary) -> DetailViewModel {
        DetailViewModel(
            title: title,
            store: store,
            catalog: catalog,
            scoreBoard: scoreBoard,
            streamingLinks: streamingLinks,
            launcher: watchLinkLauncher)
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
            let services = liveServices()
            return AppDependencies(
                modelContainer: makeContainer(.cloudKit),
                catalog: services.catalog,
                // Recent searches stay on this Apple TV; they are not synced.
                recentSearches: UserDefaultsRecentSearchStore(),
                scores: CachedScoreSource(
                    catalog: services.catalog,
                    provider: services.scoreProvider,
                    storage: FileScoreCacheStorage()),
                // Kept for the session, so reopening a title costs no request.
                streamingLinks: CachedStreamingLinkProvider(provider: services.streamingLinks),
                linkOpener: SystemLinkOpener(),
                cloudAccount: CloudKitAccountChecker(),
                observesSync: true
            )
        }

        #if DEBUG
            let dependencies = AppDependencies(
                modelContainer: makeContainer(.inMemory),
                catalog: SampleTitleCatalog(includePosters: false),
                recentSearches: InMemoryRecentSearchStore(SampleData.recentSearches),
                scores: SampleScoreSource(),
                streamingLinks: SampleStreamingLinkProvider(),
                // A test run never leaves the app.
                linkOpener: NoLinkOpener(),
                // A test run keeps its data out of iCloud, and says so.
                cloudAccount: FixedCloudAccountChecker(.signedOut)
            )
            if arguments.contains(LaunchArgument.seedWatchlist) {
                SampleData.seed(dependencies.modelContainer, includePosters: false)
            }
            return dependencies
        #else
            return AppDependencies(
                modelContainer: makeContainer(.inMemory),
                catalog: UnconfiguredTitleCatalog(),
                recentSearches: InMemoryRecentSearchStore(),
                scores: NoScoreSource(),
                streamingLinks: UnconfiguredStreamingLinkProvider(),
                linkOpener: NoLinkOpener(),
                cloudAccount: FixedCloudAccountChecker(.signedOut)
            )
        #endif
    }

    /// The TMDB catalog, the OMDb score provider and the streaming link
    /// provider, or stand-ins that report an error on every call when the
    /// build carries no keys. See
    /// `Config/Secrets.example.xcconfig`.
    private static func liveServices() -> (
        catalog: any TitleCatalog, scoreProvider: any ScoreProvider,
        streamingLinks: any StreamingLinkProvider
    ) {
        guard let credentials = try? APICredentials(bundle: .main) else {
            return (
                UnconfiguredTitleCatalog(), UnconfiguredScoreProvider(),
                UnconfiguredStreamingLinkProvider()
            )
        }
        return (
            TMDBTitleCatalog(readToken: credentials.tmdbReadToken),
            OMDbScoreProvider(apiKey: credentials.omdbAPIKey),
            StreamingAvailabilityLinkProvider(apiKey: credentials.streamingAvailabilityKey)
        )
    }

    private static func makeContainer(_ storage: PenciledInSchema.Storage) -> ModelContainer {
        do {
            return try PenciledInSchema.makeContainer(storage: storage)
        } catch {
            fatalError("Could not create the model container: \(error)")
        }
    }
}

/// The opener for test runs: it opens nothing and says so.
struct NoLinkOpener: LinkOpener {
    func open(_ url: URL) async -> Bool { false }
}

/// Launch arguments the UI tests pass.
nonisolated enum LaunchArgument {
    /// Keep data in memory and stay off the network.
    static let uiTesting = "-ui-testing"
    /// Start with the sample watchlist instead of an empty one.
    static let seedWatchlist = "-seed-watchlist"
}
