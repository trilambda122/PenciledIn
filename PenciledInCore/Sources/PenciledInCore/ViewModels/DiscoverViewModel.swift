import Foundation
import Observation

/// The Discover shelves, in the order they are shown.
public enum DiscoverShelf: String, CaseIterable, Identifiable, Sendable {
    /// What can be streamed now with a subscription.
    case popularOnStreaming
    case trending
    case nowPlaying
    case comingSoon

    public var id: Self { self }

    public var title: String {
        switch self {
        case .popularOnStreaming: "Popular on streaming"
        case .trending: "Trending this week"
        case .nowPlaying: "Now playing in theaters"
        case .comingSoon: "Coming soon"
        }
    }
}

/// The filters across the top of Discover: every service, the household's
/// services, or one service. One is selected at a time.
public enum DiscoverFilter: Hashable, Identifiable, Sendable {
    case all
    case myServices
    case service(StreamingService)

    /// The filters in the order they are shown: All, My Services, then the
    /// subscription services in the order Settings lists them.
    public static let choices: [DiscoverFilter] =
        [.all, .myServices] + StandardLinkAllowList.subscriptionServices.map(Self.service)

    public var id: String {
        switch self {
        case .all: "all"
        case .myServices: "myServices"
        case .service(let service): "service-\(service.id)"
        }
    }

    /// The label shown on the filter.
    public var title: String {
        switch self {
        case .all: "All"
        case .myServices: "My Services"
        case .service(let service): service.name
        }
    }
}

/// What a shelf is showing.
public enum ShelfContent: Equatable, Sendable {
    /// Nothing has arrived yet. The screen shows sketch placeholders.
    case loading
    case loaded([TitleSummary])
    /// TMDB answered with no titles.
    case empty
    /// The request failed. The screen shows a message and a retry button.
    case failed
}

/// The decisions behind the Discover screen.
@MainActor
@Observable
public final class DiscoverViewModel: TitleBrowsing {
    /// Shown on a shelf that could not be loaded. Never a raw error.
    public static let failureMessage = "This shelf could not be loaded."
    public static let emptyMessage = "Nothing to show here right now."
    /// Shown under the My Services filter when no services have been chosen.
    public static let noServicesMessage = "Pick the services you subscribe to in Settings."

    /// How long a loaded shelf is shown before it is fetched again.
    public static let refreshInterval: TimeInterval = 60 * 60

    public private(set) var errorMessage: String?
    public let listID: String
    public let scoreBoard: ScoreBoard

    /// The selected filter. It lasts until the app is closed; it is not
    /// saved. Call `load()` after changing it.
    public var filter: DiscoverFilter = .all
    /// The TMDB provider identifiers of the household's services, as of the
    /// last `load()`.
    public private(set) var subscribedProviderIDs: Set<Int> = []

    /// One list of titles that can be fetched and kept: a shelf, or the
    /// popular shelf as narrowed to some services.
    private enum Source: Hashable, Sendable {
        /// Popular on streaming, on the services with these TMDB provider
        /// identifiers. Empty means any subscription service.
        case popular(Set<Int>)
        case trending
        case nowPlaying
        case comingSoon
    }

    private var contents: [Source: ShelfContent] = [:]
    private var loadedAt: [Source: Date] = [:]
    private var inFlight: Set<Source> = []

    private let store: any WatchlistStore
    private let catalog: any TitleCatalog
    private let now: () -> Date

    public init(
        store: any WatchlistStore,
        catalog: any TitleCatalog,
        scoreBoard: ScoreBoard = ScoreBoard(),
        listID: String = WatchlistEntry.defaultListID,
        now: @escaping () -> Date = Date.init
    ) {
        self.store = store
        self.catalog = catalog
        self.listID = listID
        self.scoreBoard = scoreBoard
        self.now = now
    }

    // MARK: What is shown

    /// The shelves on screen. Only "Popular on streaming" can be narrowed to
    /// a service, so under any filter but All it is the only shelf: trending
    /// cannot be filtered, and the theatrical shelves are on no service.
    public var visibleShelves: [DiscoverShelf] {
        filter == .all ? DiscoverShelf.allCases : [.popularOnStreaming]
    }

    /// The heading of a shelf, which names the filter on the popular shelf:
    /// "Popular on Netflix".
    public func title(for shelf: DiscoverShelf) -> String {
        guard shelf == .popularOnStreaming else { return shelf.title }
        switch filter {
        case .all: return shelf.title
        case .myServices: return "Popular on my services"
        case .service(let service): return "Popular on \(service.name)"
        }
    }

    public func content(for shelf: DiscoverShelf) -> ShelfContent {
        // Nothing can be asked for: My Services with no services chosen.
        guard let source = source(of: shelf) else { return .empty }
        return contents[source] ?? .loading
    }

    /// The message for a shelf whose content is `.empty`.
    public func emptyMessage(for shelf: DiscoverShelf) -> String {
        source(of: shelf) == nil ? Self.noServicesMessage : Self.emptyMessage
    }

    /// Where a shelf's titles come from under the selected filter. `nil`
    /// when there is nothing to ask for.
    private func source(of shelf: DiscoverShelf) -> Source? {
        switch shelf {
        case .trending: return .trending
        case .nowPlaying: return .nowPlaying
        case .comingSoon: return .comingSoon
        case .popularOnStreaming:
            switch filter {
            case .all: return .popular([])
            case .myServices:
                // Never fall back to every service: that would show titles
                // the household cannot watch under a label that says it can.
                return subscribedProviderIDs.isEmpty ? nil : .popular(subscribedProviderIDs)
            case .service(let service): return .popular(service.tmdbProviderIDs)
            }
        }
    }

    // MARK: Loading

    /// Fetches every visible shelf that has nothing to show, failed last
    /// time, or whose titles are more than an hour old. Call it each time
    /// the screen appears, and when the filter or the household's services
    /// change.
    ///
    /// The shelves load at the same time and each fills in as it arrives. A
    /// shelf that fails does not hold up the others. What was fetched under
    /// one filter is kept, so going back to it within the hour costs nothing.
    public func load() async {
        if let providerIDs = try? store.subscribedProviderIDs() {
            subscribedProviderIDs = providerIDs
        }
        let moment = now()
        let sources = visibleShelves.compactMap(source(of:)).filter { source in
            guard let loaded = loadedAt[source] else { return true }
            return moment.timeIntervalSince(loaded) >= Self.refreshInterval
        }
        // A shelf that failed last time goes back to placeholders while it is
        // tried again.
        for source in sources where contents[source] == .failed {
            contents[source] = .loading
        }
        await fetch(sources)
    }

    /// Tries a failed shelf again.
    public func retry(_ shelf: DiscoverShelf) async {
        guard let source = source(of: shelf), contents[source] == .failed else { return }
        contents[source] = .loading
        await fetch([source])
    }

    private func fetch(_ sources: [Source]) async {
        let sources = sources.filter { inFlight.insert($0).inserted }
        guard !sources.isEmpty else { return }

        let catalog = catalog
        await withTaskGroup(of: (Source, [TitleSummary]?).self) { group in
            for source in sources {
                group.addTask {
                    let titles: [TitleSummary]?
                    switch source {
                    case .popular(let providerIDs):
                        titles = try? await catalog.popularOnStreaming(providerIDs: providerIDs)
                    case .trending: titles = try? await catalog.trendingThisWeek()
                    case .nowPlaying: titles = try? await catalog.nowPlaying()
                    case .comingSoon: titles = try? await catalog.upcoming()
                    }
                    return (source, titles)
                }
            }
            for await (source, titles) in group {
                inFlight.remove(source)
                receive(titles, for: source)
            }
        }
    }

    private func receive(_ titles: [TitleSummary]?, for source: Source) {
        guard let titles else {
            // A failed refresh leaves the titles already on the shelf.
            if loadedAt[source] == nil {
                contents[source] = .failed
            }
            return
        }
        let unique = WatchlistAddition.withoutRepeats(titles)
        contents[source] = unique.isEmpty ? .empty : .loaded(unique)
        loadedAt[source] = now()
    }

    // MARK: Actions

    public func add(_ title: TitleSummary) {
        errorMessage = WatchlistAddition.add(title, to: store)
    }

    public func dismissError() {
        errorMessage = nil
    }
}
