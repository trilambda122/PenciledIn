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

    /// How long a loaded shelf is shown before it is fetched again.
    public static let refreshInterval: TimeInterval = 60 * 60

    public private(set) var errorMessage: String?
    public let listID: String
    public let scoreBoard: ScoreBoard

    private var contents: [DiscoverShelf: ShelfContent] = [:]
    private var loadedAt: [DiscoverShelf: Date] = [:]
    private var inFlight: Set<DiscoverShelf> = []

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

    public func content(for shelf: DiscoverShelf) -> ShelfContent {
        contents[shelf] ?? .loading
    }

    // MARK: Loading

    /// Fetches every shelf that has nothing to show, failed last time, or
    /// whose titles are more than an hour old. Call it each time the screen
    /// appears.
    ///
    /// The shelves load at the same time and each fills in as it arrives. A
    /// shelf that fails does not hold up the others.
    public func load() async {
        let moment = now()
        let shelves = DiscoverShelf.allCases.filter { shelf in
            guard let loaded = loadedAt[shelf] else { return true }
            return moment.timeIntervalSince(loaded) >= Self.refreshInterval
        }
        // A shelf that failed last time goes back to placeholders while it is
        // tried again.
        for shelf in shelves where content(for: shelf) == .failed {
            contents[shelf] = .loading
        }
        await fetch(shelves)
    }

    /// Tries a failed shelf again.
    public func retry(_ shelf: DiscoverShelf) async {
        guard content(for: shelf) == .failed else { return }
        contents[shelf] = .loading
        await fetch([shelf])
    }

    private func fetch(_ shelves: [DiscoverShelf]) async {
        let shelves = shelves.filter { inFlight.insert($0).inserted }
        guard !shelves.isEmpty else { return }

        let catalog = catalog
        await withTaskGroup(of: (DiscoverShelf, [TitleSummary]?).self) { group in
            for shelf in shelves {
                group.addTask {
                    let titles: [TitleSummary]?
                    switch shelf {
                    case .popularOnStreaming:
                        titles = try? await catalog.popularOnStreaming(providerIDs: [])
                    case .trending: titles = try? await catalog.trendingThisWeek()
                    case .nowPlaying: titles = try? await catalog.nowPlaying()
                    case .comingSoon: titles = try? await catalog.upcoming()
                    }
                    return (shelf, titles)
                }
            }
            for await (shelf, titles) in group {
                inFlight.remove(shelf)
                receive(titles, for: shelf)
            }
        }
    }

    private func receive(_ titles: [TitleSummary]?, for shelf: DiscoverShelf) {
        guard let titles else {
            // A failed refresh leaves the titles already on the shelf.
            if loadedAt[shelf] == nil {
                contents[shelf] = .failed
            }
            return
        }
        let unique = WatchlistAddition.withoutRepeats(titles)
        contents[shelf] = unique.isEmpty ? .empty : .loaded(unique)
        loadedAt[shelf] = now()
    }

    // MARK: Actions

    public func add(_ title: TitleSummary) {
        errorMessage = WatchlistAddition.add(title, to: store)
    }

    public func dismissError() {
        errorMessage = nil
    }
}
