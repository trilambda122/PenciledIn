import Foundation
import Observation

/// A shelf on Discover.
public enum DiscoverShelf: Hashable, Identifiable, Sendable {
    /// What can be streamed now with a subscription.
    case popularOnStreaming
    case trending
    case nowPlaying
    case comingSoon
    /// The best-rated titles of one genre in the selected decade.
    case topRated(Genre)

    /// The shelves shown when no decade is selected, in order.
    public static let standard: [DiscoverShelf] = [
        .popularOnStreaming, .trending, .nowPlaying, .comingSoon,
    ]
    /// The shelves a decade can show, in order: one for each genre.
    public static let ofADecade: [DiscoverShelf] = Genre.allCases.map(Self.topRated)

    /// A stable name for the shelf, used in accessibility identifiers.
    public var id: String {
        switch self {
        case .popularOnStreaming: "popularOnStreaming"
        case .trending: "trending"
        case .nowPlaying: "nowPlaying"
        case .comingSoon: "comingSoon"
        case .topRated(let genre): "topRated-\(genre.id)"
        }
    }

    public var title: String {
        switch self {
        case .popularOnStreaming: "Popular on streaming"
        case .trending: "Trending this week"
        case .nowPlaying: "Now playing in theaters"
        case .comingSoon: "Coming soon"
        case .topRated(let genre): genre.title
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
    /// Shown when a decade has nothing of the selected kind on the selected
    /// services.
    public static let nothingInDecadeMessage =
        "Nothing from this decade here. Try another service, or movies in place of TV shows."

    /// How long a loaded shelf is shown before it is fetched again.
    public static let refreshInterval: TimeInterval = 60 * 60

    public private(set) var errorMessage: String?
    public let listID: String
    public let scoreBoard: ScoreBoard

    /// The selected filter. It lasts until the app is closed; it is not
    /// saved. Call `load()` after changing it.
    public var filter: DiscoverFilter = .all
    /// The selected decade, or `nil` for any. Like the filter, it is not
    /// saved. Call `load()` after changing it.
    public var decade: Decade?
    /// Whether a decade's shelves show TV shows or movies. It starts on TV
    /// shows, which is what the decades are mostly browsed for. Call
    /// `load()` after changing it.
    public var kind: MediaType = .tv
    /// The TMDB provider identifiers of the household's services, as of the
    /// last `load()`.
    public private(set) var subscribedProviderIDs: Set<Int> = []

    /// One list of titles that can be fetched and kept: a shelf, or the
    /// popular shelf as narrowed to some services.
    private enum Source: Hashable, Sendable {
        /// Popular on streaming, on the services with these TMDB provider
        /// identifiers. Empty means any subscription service.
        case popular(Set<Int>)
        /// The best of a genre and decade, on the services with these
        /// identifiers.
        case topRated(MediaType, Genre, Decade, Set<Int>)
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

    /// The shelves the selected filter and decade could show, in order.
    ///
    /// A decade has one shelf for each genre. With no decade, only "Popular
    /// on streaming" can be narrowed to a service, so under any filter but
    /// All it is the only shelf: trending cannot be filtered, and the
    /// theatrical shelves are on no service.
    private var candidateShelves: [DiscoverShelf] {
        if decade != nil { return DiscoverShelf.ofADecade }
        return filter == .all ? DiscoverShelf.standard : [.popularOnStreaming]
    }

    /// The shelves on screen. A genre with nothing in the decade is left
    /// out: old decades and single services often have none of some genre.
    public var visibleShelves: [DiscoverShelf] {
        guard decade != nil else { return candidateShelves }
        return candidateShelves.filter { content(for: $0) != .empty }
    }

    /// What to say in place of a decade's shelves when none has anything to
    /// show. `nil` when at least one shelf is on screen, and with no decade.
    public var decadeNotice: String? {
        guard decade != nil, visibleShelves.isEmpty else { return nil }
        return filterProviderIDs == nil ? Self.noServicesMessage : Self.nothingInDecadeMessage
    }

    /// The heading of a shelf. The popular shelf names the service it is
    /// narrowed to: "Popular on Netflix". A genre shelf is headed by the
    /// genre alone; the selected filters above it say the rest.
    public func title(for shelf: DiscoverShelf) -> String {
        guard shelf == .popularOnStreaming else { return shelf.title }
        switch filter {
        case .all: return shelf.title
        case .myServices: return "Popular on my services"
        case .service(let service): return "Popular on \(service.name)"
        }
    }

    /// What VoiceOver says for a shelf's heading. A genre shelf's says what
    /// the heading leaves to the filters: "Comedy, 80s TV shows".
    public func spokenTitle(for shelf: DiscoverShelf) -> String {
        guard case .topRated(let genre) = shelf, let decade else { return title(for: shelf) }
        let kindName = kind == .movie ? "movies" : "TV shows"
        return decade == .older
            ? "\(genre.title), \(kindName) before 1960"
            : "\(genre.title), \(decade.title) \(kindName)"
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

    /// The services the selected filter narrows to, as TMDB provider
    /// identifiers. Empty means any subscription service. `nil` when there
    /// is nothing to ask for: My Services with no services chosen.
    private var filterProviderIDs: Set<Int>? {
        switch filter {
        case .all: []
        // Never fall back to every service: that would show titles the
        // household cannot watch under a label that says it can.
        case .myServices: subscribedProviderIDs.isEmpty ? nil : subscribedProviderIDs
        case .service(let service): service.tmdbProviderIDs
        }
    }

    /// Where a shelf's titles come from under the selected filter and
    /// decade. `nil` when there is nothing to ask for.
    private func source(of shelf: DiscoverShelf) -> Source? {
        switch shelf {
        case .trending: return .trending
        case .nowPlaying: return .nowPlaying
        case .comingSoon: return .comingSoon
        case .popularOnStreaming:
            return filterProviderIDs.map { .popular($0) }
        case .topRated(let genre):
            guard let decade, let providerIDs = filterProviderIDs else { return nil }
            return .topRated(kind, genre, decade, providerIDs)
        }
    }

    // MARK: Loading

    /// Fetches every visible shelf that has nothing to show, failed last
    /// time, or whose titles are more than an hour old. Call it each time
    /// the screen appears, and when the filter, the decade, the kind or the
    /// household's services change.
    ///
    /// The shelves load at the same time and each fills in as it arrives. A
    /// shelf that fails does not hold up the others. What was fetched under
    /// one filter is kept, so going back to it within the hour costs nothing.
    public func load() async {
        if let providerIDs = try? store.subscribedProviderIDs() {
            subscribedProviderIDs = providerIDs
        }
        let moment = now()
        // Every shelf the filters could show, including a genre shelf that
        // was empty last time, so that it is asked for again when stale.
        let sources = candidateShelves.compactMap(source(of:)).filter { source in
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
                    case .topRated(let mediaType, let genre, let decade, let providerIDs):
                        titles = try? await catalog.topRated(
                            mediaType, genre: genre, in: decade, providerIDs: providerIDs)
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
