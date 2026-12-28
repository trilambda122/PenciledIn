import Foundation
import SwiftData
import Testing

@testable import PenciledInCore

/// A catalog that answers availability requests from a table and records
/// what was asked. The other calls are not used by the Watchlist.
actor FakeTitleCatalog: TitleCatalog {
    private let availabilityByTitleID: [String: WatchAvailability]
    private(set) var availabilityRequests: [String] = []
    private var runningRequests = 0
    private(set) var mostRequestsAtOnce = 0
    private var failing: Set<String>

    init(availability: [String: WatchAvailability] = [:], failing: Set<String> = []) {
        self.availabilityByTitleID = availability
        self.failing = failing
    }

    /// Lets requests for a title succeed from now on.
    func stopFailing(_ titleID: String) {
        failing.remove(titleID)
    }

    func availability(tmdbID: Int, mediaType: MediaType) async throws -> WatchAvailability {
        let titleID = "\(mediaType.rawValue)/\(tmdbID)"
        availabilityRequests.append(titleID)
        runningRequests += 1
        mostRequestsAtOnce = max(mostRequestsAtOnce, runningRequests)
        // Give other requests the chance to start, as a real network would.
        await Task.yield()
        await Task.yield()
        runningRequests -= 1
        if failing.contains(titleID) {
            throw TitleCatalogError.unavailable
        }
        return availabilityByTitleID[titleID] ?? .none
    }

    func search(_ query: String) async throws -> [TitleSummary] { [] }
    func trendingThisWeek() async throws -> [TitleSummary] { [] }
    func popularOnStreaming(providerIDs: Set<Int>) async throws -> [TitleSummary] { [] }
    func topRated(
        _ mediaType: MediaType, genre: Genre, in decade: Decade, providerIDs: Set<Int>
    ) async throws -> [TitleSummary] { [] }
    func nowPlaying() async throws -> [TitleSummary] { [] }
    func upcoming() async throws -> [TitleSummary] { [] }
    func detail(tmdbID: Int, mediaType: MediaType) async throws -> TitleDetail {
        throw TitleCatalogError.notFound
    }
    func imdbID(tmdbID: Int, mediaType: MediaType) async throws -> String? { nil }
}

/// A store whose every write fails, for checking the error message.
@MainActor
final class FailingWatchlistStore: WatchlistStore {
    struct Failure: Error {
        let secretDetail = "internal database path /private/var/x.sqlite"
    }

    func add(tmdbID: Int, mediaType: MediaType, title: String, posterPath: String?) throws
        -> WatchlistEntry
    { throw Failure() }
    func entries() throws -> [WatchlistEntry] { throw Failure() }
    func entry(tmdbID: Int, mediaType: MediaType) throws -> WatchlistEntry? { throw Failure() }
    func setWatched(_ isWatched: Bool, for entry: WatchlistEntry) throws { throw Failure() }
    func remove(_ entry: WatchlistEntry) throws { throw Failure() }
    func removeDuplicateEntries() throws -> Int { throw Failure() }
    func subscribedProviderIDs() throws -> Set<Int> { throw Failure() }
    func setSubscribedProviderIDs(_ providerIDs: Set<Int>) throws { throw Failure() }
}

@MainActor
@Suite("Watchlist view model")
struct WatchlistViewModelTests {
    private static let netflix = WatchProvider(id: 8, name: "Netflix")
    private static let max = WatchProvider(id: 1899, name: "Max")
    private static let hulu = WatchProvider(id: 15, name: "Hulu")
    private static let plutoTV = WatchProvider(id: 300, name: "Pluto TV")
    private static let appleTV = WatchProvider(id: 2, name: "Apple TV Store")

    /// A list of four titles: two movies and two shows, added a minute apart,
    /// with the second movie watched.
    private struct Scenario {
        let fixture: StoreFixture
        let oldMovie: WatchlistEntry
        let oldShow: WatchlistEntry
        let watchedMovie: WatchlistEntry
        let newShow: WatchlistEntry

        @MainActor init() throws {
            fixture = try StoreFixture()
            oldMovie = try fixture.store.add(
                tmdbID: 1, mediaType: .movie, title: "Old Movie", posterPath: nil)
            fixture.clock.advance(by: 60)
            oldShow = try fixture.store.add(
                tmdbID: 2, mediaType: .tv, title: "Old Show", posterPath: nil)
            fixture.clock.advance(by: 60)
            watchedMovie = try fixture.store.add(
                tmdbID: 3, mediaType: .movie, title: "Watched Movie", posterPath: nil)
            try fixture.store.setWatched(true, for: watchedMovie)
            fixture.clock.advance(by: 60)
            newShow = try fixture.store.add(
                tmdbID: 4, mediaType: .tv, title: "New Show", posterPath: nil)
        }

        /// In the order they were added, which is not the order shown.
        var entries: [WatchlistEntry] { [oldMovie, oldShow, watchedMovie, newShow] }

        @MainActor func viewModel(catalog: FakeTitleCatalog = FakeTitleCatalog())
            -> WatchlistViewModel
        {
            WatchlistViewModel(store: fixture.store, catalog: catalog)
        }
    }

    private static let standardAvailability: [String: WatchAvailability] = [
        "movie/1": WatchAvailability(subscription: [netflix, max]),
        "tv/2": WatchAvailability(subscription: [hulu], free: [plutoTV]),
        "movie/3": WatchAvailability(rent: [appleTV], buy: [appleTV]),
        "tv/4": .none,
    ]

    // MARK: Filtering and sorting

    @Test("The list starts on the All filter and shows everything, newest first")
    func allFilter() throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel()

        #expect(viewModel.filter == .all)
        #expect(
            viewModel.visibleEntries(from: scenario.entries).map(\.title) == [
                "New Show", "Watched Movie", "Old Show", "Old Movie",
            ])
    }

    @Test(
        "Each filter shows the right titles, newest first",
        arguments: [
            (WatchlistFilter.movies, ["Watched Movie", "Old Movie"]),
            (.tvShows, ["New Show", "Old Show"]),
            (.unwatched, ["New Show", "Old Show", "Old Movie"]),
            (.watched, ["Watched Movie"]),
        ])
    func filters(filter: WatchlistFilter, expected: [String]) throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel()

        viewModel.filter = filter

        #expect(viewModel.visibleEntries(from: scenario.entries).map(\.title) == expected)
    }

    @Test("The order does not depend on the order the entries arrive in")
    func sortingIsStable() throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel()

        let forwards = viewModel.visibleEntries(from: scenario.entries)
        let backwards = viewModel.visibleEntries(from: scenario.entries.reversed())

        #expect(forwards.map(\.titleID) == backwards.map(\.titleID))
    }

    @Test("Titles added at the same moment keep a fixed order")
    func sortingBreaksTies() throws {
        let fixture = try StoreFixture()
        let first = try fixture.store.add(tmdbID: 2, mediaType: .movie, title: "B", posterPath: nil)
        let second = try fixture.store.add(
            tmdbID: 1, mediaType: .movie, title: "A", posterPath: nil)
        let viewModel = WatchlistViewModel(store: fixture.store, catalog: FakeTitleCatalog())

        #expect(viewModel.visibleEntries(from: [first, second]).map(\.title) == ["A", "B"])
        #expect(viewModel.visibleEntries(from: [second, first]).map(\.title) == ["A", "B"])
    }

    @Test("Entries on another list are not shown")
    func otherListsAreHidden() throws {
        let scenario = try Scenario()
        let other = try scenario.fixture.store(forList: "someone-else")
            .add(tmdbID: 9, mediaType: .movie, title: "Not Ours", posterPath: nil)
        let viewModel = scenario.viewModel()

        let visible = viewModel.visibleEntries(from: scenario.entries + [other])

        #expect(visible.count == 4)
        #expect(!visible.contains { $0.title == "Not Ours" })
    }

    @Test(
        "The filter titles match the design",
        arguments: zip(
            WatchlistFilter.allCases,
            ["All", "Movies", "TV Shows", "Unwatched", "Watched", "My Services"]))
    func filterTitles(filter: WatchlistFilter, title: String) {
        #expect(filter.title == title)
    }

    // MARK: The count note

    @Test("The note counts what is visible")
    func countNote() throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel()

        #expect(
            viewModel.countNote(for: viewModel.visibleEntries(from: scenario.entries))
                == "4 titles, newest first")

        viewModel.filter = .watched
        #expect(
            viewModel.countNote(for: viewModel.visibleEntries(from: scenario.entries)) == "1 title")

        #expect(viewModel.countNote(for: []) == nil)
    }

    // MARK: Empty states

    @Test("An empty list points the viewer to Discover")
    func emptyList() throws {
        let fixture = try StoreFixture()
        let viewModel = WatchlistViewModel(store: fixture.store, catalog: FakeTitleCatalog())

        let state = viewModel.emptyState(allEntries: [], visibleEntries: [])

        #expect(state == .emptyList)
        #expect(state?.message.contains("Discover") == true)
    }

    @Test("A filter with no matches says so, without calling the list empty")
    func noMatches() throws {
        let fixture = try StoreFixture()
        let entry = try fixture.store.add(tmdbID: 1, mediaType: .movie, title: "A", posterPath: nil)
        let viewModel = WatchlistViewModel(store: fixture.store, catalog: FakeTitleCatalog())
        viewModel.filter = .tvShows

        let visible = viewModel.visibleEntries(from: [entry])

        #expect(visible.isEmpty)
        #expect(viewModel.emptyState(allEntries: [entry], visibleEntries: visible) == .noMatches)
    }

    @Test("There is no empty state while titles are showing")
    func noEmptyState() throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel()

        let visible = viewModel.visibleEntries(from: scenario.entries)

        #expect(viewModel.emptyState(allEntries: scenario.entries, visibleEntries: visible) == nil)
    }

    @Test("A list holding only another list's entries counts as empty")
    func emptyStateIgnoresOtherLists() throws {
        let fixture = try StoreFixture()
        let other = try fixture.store(forList: "someone-else")
            .add(tmdbID: 9, mediaType: .movie, title: "Not Ours", posterPath: nil)
        let viewModel = WatchlistViewModel(store: fixture.store, catalog: FakeTitleCatalog())

        #expect(viewModel.emptyState(allEntries: [other], visibleEntries: []) == .emptyList)
    }

    // MARK: Availability, the stub label, and My Services

    @Test("No poster has a service label before availability has loaded")
    func noStubBeforeLoading() throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel(
            catalog: FakeTitleCatalog(availability: Self.standardAvailability))

        #expect(scenario.entries.allSatisfy { viewModel.stubText(for: $0) == nil })
    }

    @Test("Each poster is labelled with its main service once availability loads")
    func stubsAfterLoading() async throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel(
            catalog: FakeTitleCatalog(availability: Self.standardAvailability))

        await viewModel.loadAvailability(for: scenario.entries)

        // The first subscription service in the catalog's order.
        #expect(viewModel.stubText(for: scenario.oldMovie) == "Netflix")
        #expect(viewModel.stubText(for: scenario.oldShow) == "Hulu")
        // Not streaming anywhere, but can be rented or bought.
        #expect(viewModel.stubText(for: scenario.watchedMovie) == "Rent or buy")
        // Not available anywhere: no label, not an empty one.
        #expect(viewModel.stubText(for: scenario.newShow) == nil)
    }

    @Test("A service the household has is preferred for the label")
    func stubPrefersSubscribedService() async throws {
        let scenario = try Scenario()
        try scenario.fixture.store.setSubscribedProviderIDs([1899, 300])
        let viewModel = scenario.viewModel(
            catalog: FakeTitleCatalog(availability: Self.standardAvailability))
        viewModel.refreshSubscribedServices()

        await viewModel.loadAvailability(for: scenario.entries)

        #expect(viewModel.subscribedProviderIDs == [1899, 300])
        // Max is second in the catalog's order but is the one the household has.
        #expect(viewModel.stubText(for: scenario.oldMovie) == "Max")
        // Pluto TV is free, and the household uses it; Hulu it does not have.
        #expect(viewModel.stubText(for: scenario.oldShow) == "Pluto TV")
    }

    @Test("A title that is only free is labelled with the free service")
    func stubForFreeOnly() async throws {
        let fixture = try StoreFixture()
        let entry = try fixture.store.add(tmdbID: 1, mediaType: .movie, title: "A", posterPath: nil)
        let catalog = FakeTitleCatalog(availability: [
            "movie/1": WatchAvailability(free: [Self.plutoTV], rent: [Self.appleTV])
        ])
        let viewModel = WatchlistViewModel(store: fixture.store, catalog: catalog)

        await viewModel.loadAvailability(for: [entry])

        #expect(viewModel.stubText(for: entry) == "Pluto TV")
    }

    @Test("My Services shows titles streaming on a service the household has")
    func myServicesFilter() async throws {
        let scenario = try Scenario()
        try scenario.fixture.store.setSubscribedProviderIDs([1899, 300, 2])
        let viewModel = scenario.viewModel(
            catalog: FakeTitleCatalog(availability: Self.standardAvailability))
        viewModel.refreshSubscribedServices()
        await viewModel.loadAvailability(for: scenario.entries)

        viewModel.filter = .myServices

        // Old Movie is on Max and Old Show is free on Pluto TV. Watched Movie
        // can only be rented from a store the household uses, which does not count.
        #expect(
            viewModel.visibleEntries(from: scenario.entries).map(\.title) == [
                "Old Show", "Old Movie",
            ])
    }

    @Test("My Services is empty, with its own message, until services are chosen")
    func myServicesWithoutServices() async throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel(
            catalog: FakeTitleCatalog(availability: Self.standardAvailability))
        viewModel.refreshSubscribedServices()
        await viewModel.loadAvailability(for: scenario.entries)
        viewModel.filter = .myServices

        let visible = viewModel.visibleEntries(from: scenario.entries)

        #expect(visible.isEmpty)
        #expect(
            viewModel.emptyState(allEntries: scenario.entries, visibleEntries: visible)
                == .noServicesChosen)
    }

    @Test("My Services leaves out titles whose availability is not known yet")
    func myServicesBeforeLoading() throws {
        let scenario = try Scenario()
        try scenario.fixture.store.setSubscribedProviderIDs([8])
        let viewModel = scenario.viewModel()
        viewModel.refreshSubscribedServices()
        viewModel.filter = .myServices

        let visible = viewModel.visibleEntries(from: scenario.entries)

        #expect(visible.isEmpty)
        #expect(
            viewModel.emptyState(allEntries: scenario.entries, visibleEntries: visible)
                == .noMatches)
    }

    @Test("Availability is requested once per title, however often loading is asked for")
    func availabilityIsCached() async throws {
        let scenario = try Scenario()
        let catalog = FakeTitleCatalog(availability: Self.standardAvailability)
        let viewModel = scenario.viewModel(catalog: catalog)

        await viewModel.loadAvailability(for: scenario.entries)
        await viewModel.loadAvailability(for: scenario.entries)
        await viewModel.loadAvailability(for: [scenario.oldMovie])

        #expect(
            await catalog.availabilityRequests.sorted() == ["movie/1", "movie/3", "tv/2", "tv/4"])
    }

    @Test("Two loads running at once do not ask for the same title twice")
    func overlappingLoads() async throws {
        let scenario = try Scenario()
        let catalog = FakeTitleCatalog(availability: Self.standardAvailability)
        let viewModel = scenario.viewModel(catalog: catalog)

        // Both tasks stay on the main actor, as two view tasks would.
        let first = Task { await viewModel.loadAvailability(for: scenario.entries) }
        let second = Task { await viewModel.loadAvailability(for: scenario.entries) }
        await first.value
        await second.value

        #expect(await catalog.availabilityRequests.count == 4)
        #expect(viewModel.stubText(for: scenario.oldMovie) == "Netflix")
    }

    @Test("Only a few availability requests run at once")
    func availabilityIsThrottled() async throws {
        let fixture = try StoreFixture()
        let entries = try (1...30).map {
            try fixture.store.add(
                tmdbID: $0, mediaType: .movie, title: "Movie \($0)", posterPath: nil)
        }
        let catalog = FakeTitleCatalog()
        let viewModel = WatchlistViewModel(store: fixture.store, catalog: catalog)

        await viewModel.loadAvailability(for: entries)

        #expect(await catalog.availabilityRequests.count == 30)
        #expect(await catalog.mostRequestsAtOnce <= 4)
    }

    @Test("A failed availability request leaves the poster unlabelled and is retried later")
    func failedAvailabilityIsRetried() async throws {
        let scenario = try Scenario()
        let catalog = FakeTitleCatalog(
            availability: Self.standardAvailability, failing: ["movie/1"])
        let viewModel = scenario.viewModel(catalog: catalog)

        await viewModel.loadAvailability(for: scenario.entries)

        #expect(viewModel.stubText(for: scenario.oldMovie) == nil)
        #expect(viewModel.stubText(for: scenario.oldShow) == "Hulu")
        #expect(viewModel.errorMessage == nil)

        await catalog.stopFailing("movie/1")
        await viewModel.loadAvailability(for: scenario.entries)

        #expect(viewModel.stubText(for: scenario.oldMovie) == "Netflix")
        // Only the failed title was asked for again.
        #expect(await catalog.availabilityRequests.count == 5)
    }

    @Test("Availability is not requested for another list's entries")
    func availabilityIgnoresOtherLists() async throws {
        let fixture = try StoreFixture()
        let other = try fixture.store(forList: "someone-else")
            .add(tmdbID: 9, mediaType: .movie, title: "Not Ours", posterPath: nil)
        let catalog = FakeTitleCatalog()
        let viewModel = WatchlistViewModel(store: fixture.store, catalog: catalog)

        await viewModel.loadAvailability(for: [other])

        #expect(await catalog.availabilityRequests.isEmpty)
    }

    // MARK: Captions and accessibility

    @Test("The caption says what kind of title it is and whether it was watched")
    func captions() throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel()

        #expect(viewModel.caption(for: scenario.oldMovie) == "Movie")
        #expect(viewModel.caption(for: scenario.oldShow) == "TV Show")
        #expect(viewModel.caption(for: scenario.watchedMovie) == "Movie · Watched")
    }

    @Test("The focused poster's caption shows its scores once they are known")
    func captionShowsScores() async throws {
        let scenario = try Scenario()
        let source = FakeTitleScoreSource([
            "movie/1": SampleScores.matrix, "movie/3": Scores(imdb: 6.1),
        ])
        let viewModel = WatchlistViewModel(
            store: scenario.fixture.store, catalog: FakeTitleCatalog(),
            scoreBoard: ScoreBoard(source: source, pause: .zero))
        #expect(viewModel.spokenScores(for: scenario.oldMovie) == nil)

        await viewModel.loadScores(for: scenario.oldMovie)
        await viewModel.loadScores(for: scenario.oldShow)
        await viewModel.loadScores(for: scenario.watchedMovie)

        #expect(viewModel.caption(for: scenario.oldMovie) == "IMDb 8.7 · RT 83%")
        #expect(
            viewModel.spokenScores(for: scenario.oldMovie)
                == "IMDb 8.7, Rotten Tomatoes 83 percent")
        // No scores for the show: the plain caption stays.
        #expect(viewModel.caption(for: scenario.oldShow) == "TV Show")
        #expect(viewModel.spokenScores(for: scenario.oldShow) == nil)
        #expect(viewModel.caption(for: scenario.watchedMovie) == "IMDb 6.1")
        #expect(await source.requests == ["movie/1", "tv/2", "movie/3"])
    }

    @Test("VoiceOver reads the title, the media type, and watched or unwatched")
    func accessibilityLabels() throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel()

        #expect(
            viewModel.accessibilityLabel(for: scenario.oldMovie) == "Old Movie, movie, unwatched")
        #expect(
            viewModel.accessibilityLabel(for: scenario.oldShow) == "Old Show, TV show, unwatched")
        #expect(
            viewModel.accessibilityLabel(for: scenario.watchedMovie)
                == "Watched Movie, movie, watched")
    }

    // MARK: Actions

    @Test("Toggling watched marks an unwatched title watched, with the date, and back")
    func toggleWatched() throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel()

        #expect(viewModel.watchedActionTitle(for: scenario.oldMovie) == "Mark Watched")
        viewModel.toggleWatched(scenario.oldMovie)

        #expect(scenario.oldMovie.isWatched)
        #expect(scenario.oldMovie.dateWatched == scenario.fixture.clock.now)
        #expect(viewModel.watchedActionTitle(for: scenario.oldMovie) == "Mark Unwatched")

        viewModel.toggleWatched(scenario.oldMovie)

        #expect(!scenario.oldMovie.isWatched)
        #expect(scenario.oldMovie.dateWatched == nil)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("A title marked watched moves from Unwatched to Watched and stays on the list")
    func watchedTitleChangesFilter() throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel()

        viewModel.toggleWatched(scenario.newShow)

        viewModel.filter = .unwatched
        #expect(
            !viewModel.visibleEntries(from: scenario.entries).contains { $0.title == "New Show" })
        viewModel.filter = .watched
        #expect(
            viewModel.visibleEntries(from: scenario.entries).contains { $0.title == "New Show" })
        #expect(try scenario.fixture.savedEntryCount() == 4)
    }

    @Test("Removing a title deletes it from the store")
    func remove() throws {
        let scenario = try Scenario()
        let viewModel = scenario.viewModel()

        viewModel.remove(scenario.oldShow)

        #expect(
            try scenario.fixture.store.entries().map(\.title) == [
                "New Show", "Watched Movie", "Old Movie",
            ])
        #expect(viewModel.errorMessage == nil)
    }

    @Test("A failed change shows a plain message with nothing from the underlying error")
    func failedChange() throws {
        let scenario = try Scenario()
        let viewModel = WatchlistViewModel(
            store: FailingWatchlistStore(), catalog: FakeTitleCatalog())

        viewModel.toggleWatched(scenario.oldMovie)

        let message = try #require(viewModel.errorMessage)
        #expect(message == "That change could not be saved. Try again.")
        #expect(!message.contains("sqlite"))
        #expect(!scenario.oldMovie.isWatched)

        viewModel.remove(scenario.oldMovie)
        #expect(viewModel.errorMessage != nil)

        viewModel.dismissError()
        #expect(viewModel.errorMessage == nil)
    }

    @Test("A successful change clears an earlier error message")
    func successClearsError() throws {
        let scenario = try Scenario()
        let failing = WatchlistViewModel(
            store: FailingWatchlistStore(), catalog: FakeTitleCatalog())
        failing.toggleWatched(scenario.oldMovie)
        #expect(failing.errorMessage != nil)

        let viewModel = scenario.viewModel()
        viewModel.toggleWatched(scenario.oldMovie)

        #expect(viewModel.errorMessage == nil)
    }

    @Test("When the services cannot be read, the last known selection stays")
    func servicesReadFailure() throws {
        let viewModel = WatchlistViewModel(
            store: FailingWatchlistStore(), catalog: FakeTitleCatalog())

        viewModel.refreshSubscribedServices()

        #expect(viewModel.subscribedProviderIDs.isEmpty)
        #expect(viewModel.errorMessage == nil)
    }
}
