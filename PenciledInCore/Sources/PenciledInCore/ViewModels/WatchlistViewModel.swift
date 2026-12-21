import Foundation
import Observation

/// The filters across the top of the Watchlist.
public enum WatchlistFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case movies
    case tvShows
    case unwatched
    case watched
    case myServices

    public var id: String { rawValue }

    /// The label shown on the filter.
    public var title: String {
        switch self {
        case .all: "All"
        case .movies: "Movies"
        case .tvShows: "TV Shows"
        case .unwatched: "Unwatched"
        case .watched: "Watched"
        case .myServices: "My Services"
        }
    }
}

/// What the Watchlist shows in place of the grid when there is nothing to list.
public enum WatchlistEmptyState: Equatable, Sendable {
    /// Nothing has been added yet.
    case emptyList
    /// The list has titles, but none pass the selected filter.
    case noMatches
    /// The My Services filter is on and no services have been chosen.
    case noServicesChosen

    public var title: String {
        switch self {
        case .emptyList: "Nothing penciled in yet"
        case .noMatches: "Nothing here"
        case .noServicesChosen: "No services chosen"
        }
    }

    public var message: String {
        switch self {
        case .emptyList: "Find something to watch in Discover or Search."
        case .noMatches: "No titles on your list match this filter."
        case .noServicesChosen: "Pick the services you subscribe to in Settings."
        }
    }
}

/// The state and decisions behind the Watchlist screen.
///
/// The screen reads the entries itself, through a SwiftData query, so iCloud
/// changes appear automatically. It hands them to this view model, which
/// decides what is visible, how each poster is labelled, and what a button
/// press does. Every change goes through the `WatchlistStore`.
@MainActor
@Observable
public final class WatchlistViewModel {
    /// How many availability requests run at once.
    private static let concurrentRequests = 4

    /// The selected filter.
    public var filter: WatchlistFilter = .all

    /// A plain message to show when a change could not be saved. It never
    /// contains text from an underlying error.
    public private(set) var errorMessage: String?

    /// The TMDB provider identifiers of the household's services.
    public private(set) var subscribedProviderIDs: Set<Int> = []

    /// Where each title can be watched, by `titleID`, as far as is known.
    private var availability: [String: WatchAvailability] = [:]
    /// Titles whose availability is being fetched right now.
    private var loading: Set<String> = []

    private let store: any WatchlistStore
    private let catalog: any TitleCatalog
    private let scoreBoard: ScoreBoard
    private let listID: String

    public init(
        store: any WatchlistStore,
        catalog: any TitleCatalog,
        scoreBoard: ScoreBoard = ScoreBoard(),
        listID: String = WatchlistEntry.defaultListID
    ) {
        self.store = store
        self.catalog = catalog
        self.scoreBoard = scoreBoard
        self.listID = listID
    }

    // MARK: What is shown

    /// The entries that pass the selected filter, newest first.
    public func visibleEntries(from entries: [WatchlistEntry]) -> [WatchlistEntry] {
        entries
            .filter { $0.listID == listID && passesFilter($0) }
            .sorted {
                ($0.dateAdded, $1.titleID) > ($1.dateAdded, $0.titleID)
            }
    }

    private func passesFilter(_ entry: WatchlistEntry) -> Bool {
        switch filter {
        case .all: true
        case .movies: entry.mediaType == .movie
        case .tvShows: entry.mediaType == .tv
        case .unwatched: !entry.isWatched
        case .watched: entry.isWatched
        case .myServices: isOnSubscribedService(entry)
        }
    }

    /// Whether the title streams, by subscription or free, on a service the
    /// household has. A title whose availability is not known yet does not.
    private func isOnSubscribedService(_ entry: WatchlistEntry) -> Bool {
        guard let known = availability[entry.titleID] else { return false }
        return (known.subscription + known.free).contains { subscribedProviderIDs.contains($0.id) }
    }

    /// The handwritten note beside the heading, such as "14 titles, newest
    /// first". `nil` when nothing is visible.
    public func countNote(for visibleEntries: [WatchlistEntry]) -> String? {
        switch visibleEntries.count {
        case 0: nil
        case 1: "1 title"
        default: "\(visibleEntries.count) titles, newest first"
        }
    }

    /// What to show in place of the grid, or `nil` when there are titles to list.
    public func emptyState(
        allEntries: [WatchlistEntry],
        visibleEntries: [WatchlistEntry]
    ) -> WatchlistEmptyState? {
        guard visibleEntries.isEmpty else { return nil }
        if !allEntries.contains(where: { $0.listID == listID }) {
            return .emptyList
        }
        if filter == .myServices && subscribedProviderIDs.isEmpty {
            return .noServicesChosen
        }
        return .noMatches
    }

    // MARK: How a poster is labelled

    /// The ticket-stub label for a poster: the main service streaming the
    /// title. A service the household has comes first. `nil` when availability
    /// is not known or the title is not available anywhere.
    public func stubText(for entry: WatchlistEntry) -> String? {
        guard let known = availability[entry.titleID] else { return nil }
        let streaming = known.subscription + known.free
        if let mine = streaming.first(where: { subscribedProviderIDs.contains($0.id) }) {
            return mine.name
        }
        if let first = streaming.first {
            return first.name
        }
        if !known.rent.isEmpty || !known.buy.isEmpty {
            return "Rent or buy"
        }
        return nil
    }

    /// The line under a focused poster's title: its scores, such as "IMDb 8.7
    /// · RT 83%", once they are known, and until then what it is.
    public func caption(for entry: WatchlistEntry) -> String {
        if let line = scoreBoard.scores(for: entry.titleID)?.browsingLine {
            return line
        }
        let kind = entry.mediaType == .movie ? "Movie" : "TV Show"
        return entry.isWatched ? "\(kind) · Watched" : kind
    }

    /// The scores as VoiceOver reads them after the poster's label, or `nil`
    /// when none are known.
    public func spokenScores(for entry: WatchlistEntry) -> String? {
        scoreBoard.scores(for: entry.titleID)?.spokenBrowsingLine
    }

    /// Fetches the scores of the focused poster. The screen runs this in a
    /// task tied to focus, so moving on before the pause ends cancels it.
    public func loadScores(for entry: WatchlistEntry) async {
        await scoreBoard.load(tmdbID: entry.tmdbID, mediaType: entry.mediaType)
    }

    /// What VoiceOver reads for a poster: the title, the media type, and
    /// watched or unwatched.
    public func accessibilityLabel(for entry: WatchlistEntry) -> String {
        let kind = entry.mediaType == .movie ? "movie" : "TV show"
        return "\(entry.title), \(kind), \(entry.isWatched ? "watched" : "unwatched")"
    }

    /// The label of the button that toggles watched for an entry.
    public func watchedActionTitle(for entry: WatchlistEntry) -> String {
        entry.isWatched ? "Mark Unwatched" : "Mark Watched"
    }

    // MARK: Loading

    /// Reads the household's services from the store.
    public func refreshSubscribedServices() {
        // On failure the last known selection stays in place.
        if let providerIDs = try? store.subscribedProviderIDs() {
            subscribedProviderIDs = providerIDs
        }
    }

    /// Fetches where each title can be watched, for the titles not known yet.
    ///
    /// A failure leaves that poster without a label and is tried again the
    /// next time this is called. It never blocks or interrupts the screen.
    public func loadAvailability(for entries: [WatchlistEntry]) async {
        struct Request: Sendable {
            let titleID: String
            let tmdbID: Int
            let mediaType: MediaType
        }

        var requests: [Request] = []
        for entry in entries where entry.listID == listID {
            let titleID = entry.titleID
            guard availability[titleID] == nil, loading.insert(titleID).inserted else { continue }
            requests.append(
                Request(titleID: titleID, tmdbID: entry.tmdbID, mediaType: entry.mediaType))
        }
        guard !requests.isEmpty else { return }

        let catalog = catalog
        await withTaskGroup(of: (String, WatchAvailability?).self) { group in
            func start(_ request: Request) {
                group.addTask {
                    let result = try? await catalog.availability(
                        tmdbID: request.tmdbID, mediaType: request.mediaType)
                    return (request.titleID, result)
                }
            }

            var next = 0
            while next < min(Self.concurrentRequests, requests.count) {
                start(requests[next])
                next += 1
            }
            for await (titleID, result) in group {
                loading.remove(titleID)
                if let result {
                    availability[titleID] = result
                }
                if next < requests.count {
                    start(requests[next])
                    next += 1
                }
            }
        }
    }

    // MARK: Actions

    /// Marks an entry watched if it is unwatched, and the reverse.
    public func toggleWatched(_ entry: WatchlistEntry) {
        perform { try store.setWatched(!entry.isWatched, for: entry) }
    }

    /// Removes an entry from the list. The screen asks for confirmation first.
    public func remove(_ entry: WatchlistEntry) {
        perform { try store.remove(entry) }
    }

    public func dismissError() {
        errorMessage = nil
    }

    private func perform(_ change: () throws -> Void) {
        do {
            try change()
            errorMessage = nil
        } catch {
            errorMessage = "That change could not be saved. Try again."
        }
    }
}
