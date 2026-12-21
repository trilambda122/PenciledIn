import Foundation
import Observation

/// What the Search screen is showing beneath the keyboard.
public enum SearchState: Equatable, Sendable {
    /// Nothing has been typed.
    case idle
    /// The first results for what was typed are on their way. The screen
    /// shows sketch placeholders.
    case searching
    case results([TitleSummary])
    /// TMDB found nothing for the search.
    case noResults
    /// The search failed. The screen shows a message and a retry button.
    case failed
}

/// The decisions behind the Search screen.
@MainActor
@Observable
public final class SearchViewModel: TitleBrowsing {
    public static let resultsHeading = "Movies and TV shows"
    public static let recentSearchesLabel = "Recent searches"
    public static let idleMessage = "Search for a movie or TV show by name."
    /// Shown when a search fails. Never a raw error.
    public static let failureMessage = "Search is not available right now."
    /// The longest search sent to TMDB.
    public static let maximumQueryLength = 100

    /// The text in the search field. The screen binds the field to it and
    /// calls `search()` whenever it changes.
    public var query = ""

    public private(set) var state: SearchState = .idle
    public private(set) var recentSearches: [String]
    public private(set) var errorMessage: String?
    public let listID: String
    public let scoreBoard: ScoreBoard

    /// The search the current results or failure belong to.
    private var answeredQuery: String?

    private let store: any WatchlistStore
    private let catalog: any TitleCatalog
    private let recents: any RecentSearchStore
    private let pause: Duration

    /// - Parameter pause: How long typing must stop before a search is sent,
    ///   so that each letter does not cost a request.
    public init(
        store: any WatchlistStore,
        catalog: any TitleCatalog,
        recents: any RecentSearchStore,
        scoreBoard: ScoreBoard = ScoreBoard(),
        listID: String = WatchlistEntry.defaultListID,
        pause: Duration = .milliseconds(400)
    ) {
        self.store = store
        self.catalog = catalog
        self.recents = recents
        self.listID = listID
        self.scoreBoard = scoreBoard
        self.pause = pause
        self.recentSearches = recents.recentSearches()
    }

    /// The search as it is sent: tidied, and cut to the maximum length.
    private var searchText: String {
        let words = query.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(words.prefix(Self.maximumQueryLength))
    }

    /// The message under the "nothing found" heading.
    public var noResultsMessage: String {
        "Nothing found for “\(answeredQuery ?? searchText)”."
    }

    // MARK: Searching

    /// Searches for what is in the field, once typing has paused.
    ///
    /// The screen runs this in a task tied to the field's text, so a new
    /// letter cancels the search for the old text. Results already on screen
    /// stay until the new ones arrive.
    public func search() async {
        let text = searchText
        guard !text.isEmpty else {
            state = .idle
            answeredQuery = nil
            return
        }
        // Coming back to the tab re-runs the task; the answer is still good.
        if answeredQuery == text, state != .failed { return }

        if case .results = state {
            // Keep them on screen rather than flashing placeholders.
        } else {
            state = .searching
        }

        do {
            try await Task.sleep(for: pause)
            let titles = try await catalog.search(text)
            // The field may have changed while the request was out.
            guard !Task.isCancelled, searchText == text else { return }
            let unique = WatchlistAddition.withoutRepeats(titles)
            state = unique.isEmpty ? .noResults : .results(unique)
            answeredQuery = text
        } catch {
            guard !Task.isCancelled, searchText == text else { return }
            state = .failed
            answeredQuery = text
        }
    }

    /// Runs a failed search again, without the typing pause mattering.
    public func retry() async {
        guard state == .failed else { return }
        answeredQuery = nil
        await search()
    }

    /// Puts a recent search back in the field.
    public func useRecentSearch(_ search: String) {
        query = search
    }

    // MARK: Actions

    /// Adds a result to the watchlist and remembers the search that found it.
    ///
    /// Only a search that led to a title is remembered, so half-typed words
    /// do not fill the recent searches.
    public func add(_ title: TitleSummary) {
        errorMessage = WatchlistAddition.add(title, to: store)
        if errorMessage == nil, let answeredQuery {
            recents.record(answeredQuery)
            recentSearches = recents.recentSearches()
        }
    }

    public func dismissError() {
        errorMessage = nil
    }
}
