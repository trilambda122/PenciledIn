import Foundation
import Testing

@testable import PenciledInCore

@MainActor
@Suite("Search view model")
struct SearchViewModelTests {
    private let fixture: StoreFixture
    private let recents = InMemoryRecentSearchStore()

    init() throws {
        fixture = try StoreFixture()
    }

    private static let matrixResults = [SampleTitles.matrix, SampleTitles.reloaded]

    private func catalog() -> FakeBrowseCatalog {
        FakeBrowseCatalog(searchResults: [
            "matrix": Self.matrixResults,
            "breaking bad": [SampleTitles.breakingBad],
        ])
    }

    private func viewModel(_ catalog: FakeBrowseCatalog, pause: Duration = .zero)
        -> SearchViewModel
    {
        SearchViewModel(store: fixture.store, catalog: catalog, recents: recents, pause: pause)
    }

    // MARK: Searching

    @Test("Nothing typed: idle, and TMDB is not called")
    func idle() async {
        let catalog = catalog()
        let viewModel = viewModel(catalog)
        #expect(viewModel.state == .idle)

        viewModel.query = "   "
        await viewModel.search()

        #expect(viewModel.state == .idle)
        #expect(await catalog.calls.isEmpty)
    }

    @Test("A search shows its results")
    func results() async {
        let catalog = catalog()
        let viewModel = viewModel(catalog)
        viewModel.query = "matrix"
        await viewModel.search()

        #expect(viewModel.state == .results(Self.matrixResults))
        #expect(await catalog.searches == ["matrix"])
    }

    @Test("Space around and inside the search is tidied before it is sent")
    func tidiesQuery() async {
        let catalog = catalog()
        let viewModel = viewModel(catalog)
        viewModel.query = "  breaking   bad "
        await viewModel.search()

        #expect(viewModel.state == .results([SampleTitles.breakingBad]))
        #expect(await catalog.searches == ["breaking bad"])
    }

    @Test("An overlong search is cut to the maximum length")
    func overlongQuery() async {
        let catalog = catalog()
        let viewModel = viewModel(catalog)
        viewModel.query = String(repeating: "a", count: 5_000)
        await viewModel.search()

        let sent = await catalog.searches
        #expect(sent.count == 1)
        #expect(sent.first?.count == SearchViewModel.maximumQueryLength)
    }

    @Test("A search that finds nothing says so, naming the search")
    func noResults() async {
        let viewModel = viewModel(catalog())
        viewModel.query = "zzzz"
        await viewModel.search()

        #expect(viewModel.state == .noResults)
        #expect(viewModel.noResultsMessage == "Nothing found for “zzzz”.")
    }

    @Test("A repeated result is shown once")
    func repeatsRemoved() async {
        let catalog = FakeBrowseCatalog(searchResults: [
            "matrix": [SampleTitles.matrix, SampleTitles.matrix, SampleTitles.tv603]
        ])
        let viewModel = viewModel(catalog)
        viewModel.query = "matrix"
        await viewModel.search()
        #expect(viewModel.state == .results([SampleTitles.matrix, SampleTitles.tv603]))
    }

    @Test("Clearing the field returns to idle")
    func clearing() async {
        let viewModel = viewModel(catalog())
        viewModel.query = "matrix"
        await viewModel.search()
        viewModel.query = ""
        await viewModel.search()
        #expect(viewModel.state == .idle)
    }

    @Test("Coming back to the tab does not repeat an answered search")
    func answeredSearchIsNotRepeated() async {
        let catalog = catalog()
        let viewModel = viewModel(catalog)
        viewModel.query = "matrix"
        await viewModel.search()
        await viewModel.search()
        #expect(await catalog.searches == ["matrix"])
    }

    @Test("Placeholders show while the first search is out")
    func searchingState() async {
        let viewModel = viewModel(catalog(), pause: .seconds(60))
        viewModel.query = "matrix"
        let task = Task { await viewModel.search() }
        await Task.yield()

        #expect(viewModel.state == .searching)
        task.cancel()
        await task.value
    }

    @Test("Results stay on screen while a changed search is out")
    func resultsStayWhileTyping() async {
        let catalog = catalog()
        let viewModel = viewModel(catalog)
        viewModel.query = "matrix"
        await viewModel.search()

        await catalog.holdAnswers()
        viewModel.query = "breaking bad"
        let next = Task { await viewModel.search() }
        while await catalog.searches.count < 2 {
            await Task.yield()
        }
        // The request is out; the old results have not been replaced by
        // placeholders.
        #expect(viewModel.state == .results(Self.matrixResults))

        await catalog.releaseAnswers()
        await next.value
        #expect(viewModel.state == .results([SampleTitles.breakingBad]))
    }

    // MARK: Typing

    @Test("A letter typed during the pause cancels the search for the old text")
    func typingCancels() async {
        let catalog = catalog()
        let viewModel = viewModel(catalog, pause: .seconds(60))
        viewModel.query = "mat"
        let stale = Task { await viewModel.search() }
        await Task.yield()

        // The screen cancels the task when the field changes.
        stale.cancel()
        await stale.value

        #expect(await catalog.calls.isEmpty)
    }

    @Test("An answer for text that has since changed is dropped")
    func staleAnswerDropped() async {
        let catalog = catalog()
        let viewModel = viewModel(catalog)
        viewModel.query = "matrix"
        let stale = Task { await viewModel.search() }
        // Changed before the answer arrives, without cancelling the task.
        viewModel.query = "breaking bad"
        await stale.value
        #expect(viewModel.state != .results(Self.matrixResults))

        await viewModel.search()
        #expect(viewModel.state == .results([SampleTitles.breakingBad]))
    }

    // MARK: Failure

    @Test("A failed search shows the failed state, then retry runs it again")
    func failureAndRetry() async {
        let catalog = catalog()
        await catalog.fail(.search("matrix"))
        let viewModel = viewModel(catalog)
        viewModel.query = "matrix"
        await viewModel.search()
        #expect(viewModel.state == .failed)

        await catalog.stopFailing(.search("matrix"))
        await viewModel.retry()

        #expect(viewModel.state == .results(Self.matrixResults))
        #expect(await catalog.searches == ["matrix", "matrix"])
    }

    @Test("Coming back to the tab after a failure tries again")
    func failureIsRetriedOnReturn() async {
        let catalog = catalog()
        await catalog.fail(.search("matrix"))
        let viewModel = viewModel(catalog)
        viewModel.query = "matrix"
        await viewModel.search()
        await catalog.stopFailing(.search("matrix"))

        await viewModel.search()

        #expect(viewModel.state == .results(Self.matrixResults))
    }

    @Test("Retry does nothing unless the search failed")
    func retryIgnored() async {
        let catalog = catalog()
        let viewModel = viewModel(catalog)
        viewModel.query = "matrix"
        await viewModel.search()
        await viewModel.retry()
        #expect(await catalog.searches == ["matrix"])
    }

    @Test("The messages are plain text with nothing from a web service")
    func messages() {
        #expect(SearchViewModel.failureMessage == "Search is not available right now.")
        #expect(SearchViewModel.resultsHeading == "Movies and TV shows")
    }

    // MARK: Adding and recent searches

    @Test("Selecting a result adds it to the watchlist")
    func add() async throws {
        let viewModel = viewModel(catalog())
        viewModel.query = "matrix"
        await viewModel.search()
        viewModel.add(SampleTitles.matrix)

        let entry = try #require(try fixture.store.entry(tmdbID: 603, mediaType: .movie))
        #expect(entry.title == "The Matrix")
        #expect(viewModel.errorMessage == nil)
    }

    @Test("A search is remembered when it leads to an added title")
    func addRemembersSearch() async {
        let viewModel = viewModel(catalog())
        viewModel.query = " Matrix".lowercased()
        await viewModel.search()
        #expect(viewModel.recentSearches == [])

        viewModel.add(SampleTitles.matrix)

        #expect(viewModel.recentSearches == ["matrix"])
        #expect(recents.recentSearches() == ["matrix"])
    }

    @Test("Searches that add nothing are not remembered")
    func unusedSearchesAreNotRemembered() async {
        let viewModel = viewModel(catalog())
        for text in ["m", "ma", "matrix", "zzzz"] {
            viewModel.query = text
            await viewModel.search()
        }
        #expect(recents.recentSearches() == [])
    }

    @Test("A failed add is not remembered and shows a plain message")
    func failedAdd() async {
        let viewModel = SearchViewModel(
            store: FailingWatchlistStore(), catalog: catalog(), recents: recents, pause: .zero)
        viewModel.query = "matrix"
        await viewModel.search()
        viewModel.add(SampleTitles.matrix)

        #expect(viewModel.errorMessage == "That title could not be added. Try again.")
        #expect(recents.recentSearches() == [])

        viewModel.dismissError()
        #expect(viewModel.errorMessage == nil)
    }

    @Test("Saved recent searches are shown from the start")
    func recentsAtStart() {
        let saved = InMemoryRecentSearchStore(["harbor", "heist"])
        let viewModel = SearchViewModel(
            store: fixture.store, catalog: catalog(), recents: saved, pause: .zero)
        #expect(viewModel.recentSearches == ["harbor", "heist"])
    }

    @Test("Choosing a recent search puts it in the field and finds its results")
    func useRecentSearch() async {
        let viewModel = viewModel(catalog())
        viewModel.useRecentSearch("matrix")
        #expect(viewModel.query == "matrix")

        await viewModel.search()
        #expect(viewModel.state == .results(Self.matrixResults))
    }
}
