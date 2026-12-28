import Foundation
import Testing

@testable import PenciledInCore

@MainActor
@Suite("Discover view model")
struct DiscoverViewModelTests {
    private let fixture: StoreFixture

    init() throws {
        fixture = try StoreFixture()
    }

    private func viewModel(_ catalog: FakeBrowseCatalog, clock: TestClock? = nil)
        -> DiscoverViewModel
    {
        if let clock {
            return DiscoverViewModel(store: fixture.store, catalog: catalog) { clock.now }
        }
        return DiscoverViewModel(store: fixture.store, catalog: catalog)
    }

    private func loadedCatalog() -> FakeBrowseCatalog {
        FakeBrowseCatalog(
            popular: [SampleTitles.breakingBad, SampleTitles.reloaded],
            trending: [SampleTitles.matrix, SampleTitles.breakingBad],
            nowPlaying: [SampleTitles.reloaded],
            upcoming: [SampleTitles.undated])
    }

    // MARK: Shelves

    @Test("Four shelves, what can be streamed now first")
    func shelfOrder() {
        #expect(
            DiscoverShelf.standard == [.popularOnStreaming, .trending, .nowPlaying, .comingSoon])
        #expect(
            DiscoverShelf.standard.map(\.title) == [
                "Popular on streaming", "Trending this week", "Now playing in theaters",
                "Coming soon",
            ])
    }

    @Test("Every shelf shows placeholders before anything loads")
    func startsLoading() {
        let viewModel = viewModel(FakeBrowseCatalog())
        for shelf in DiscoverShelf.standard {
            #expect(viewModel.content(for: shelf) == .loading)
        }
    }

    @Test("Loading fills each shelf from its own TMDB list")
    func loads() async {
        let catalog = loadedCatalog()
        let viewModel = viewModel(catalog)
        await viewModel.load()

        #expect(
            viewModel.content(for: .trending)
                == .loaded([SampleTitles.matrix, SampleTitles.breakingBad]))
        #expect(viewModel.content(for: .nowPlaying) == .loaded([SampleTitles.reloaded]))
        #expect(viewModel.content(for: .comingSoon) == .loaded([SampleTitles.undated]))
        // Popular on streaming looks on every subscription service.
        #expect(
            viewModel.content(for: .popularOnStreaming)
                == .loaded([SampleTitles.breakingBad, SampleTitles.reloaded]))
        #expect(await Set(catalog.calls) == [.popular([]), .trending, .nowPlaying, .upcoming])
    }

    @Test("A shelf with no titles says so")
    func emptyShelf() async {
        let viewModel = viewModel(FakeBrowseCatalog(trending: [SampleTitles.matrix]))
        await viewModel.load()
        #expect(viewModel.content(for: .nowPlaying) == .empty)
    }

    @Test("A title repeated in one shelf is shown once")
    func repeatsRemoved() async {
        let catalog = FakeBrowseCatalog(
            trending: [SampleTitles.matrix, SampleTitles.tv603, SampleTitles.matrix])
        let viewModel = viewModel(catalog)
        await viewModel.load()
        // The TV show shares the movie's number but is a different title.
        #expect(
            viewModel.content(for: .trending) == .loaded([SampleTitles.matrix, SampleTitles.tv603]))
    }

    // MARK: Filter

    private var netflix: StreamingService {
        get throws { try #require(StandardLinkAllowList().service(id: "netflix")) }
    }

    @Test("The filters are All, My Services, then the subscription services")
    func filterChoices() {
        #expect(
            DiscoverFilter.choices.map(\.title) == [
                "All", "My Services", "Netflix", "HBO Max", "Hulu", "Disney+", "Prime Video",
                "Apple TV", "Peacock", "Paramount+",
            ])
        #expect(Set(DiscoverFilter.choices.map(\.id)).count == DiscoverFilter.choices.count)
        #expect(
            DiscoverFilter.choices.prefix(3).map(\.id) == ["all", "myServices", "service-netflix"])
    }

    @Test("Discover starts on All, with every shelf")
    func startsOnAll() {
        let viewModel = viewModel(FakeBrowseCatalog())
        #expect(viewModel.filter == .all)
        #expect(viewModel.decade == nil)
        #expect(viewModel.visibleShelves == DiscoverShelf.standard)
        #expect(viewModel.title(for: .popularOnStreaming) == "Popular on streaming")
    }

    @Test("A service filter leaves only the popular shelf, narrowed to that service")
    func serviceFilter() async throws {
        let catalog = loadedCatalog()
        await catalog.setShelf(.popular([8, 175, 1796]), to: [SampleTitles.breakingBad])
        let viewModel = viewModel(catalog)
        viewModel.filter = .service(try netflix)
        await viewModel.load()

        #expect(viewModel.visibleShelves == [.popularOnStreaming])
        #expect(viewModel.title(for: .popularOnStreaming) == "Popular on Netflix")
        #expect(viewModel.content(for: .popularOnStreaming) == .loaded([SampleTitles.breakingBad]))
        // Every one of the service's plans is asked for, and no other shelf.
        #expect(await catalog.calls == [.popular([8, 175, 1796])])
    }

    @Test("My Services narrows the popular shelf to the household's services")
    func myServicesFilter() async throws {
        try fixture.store.setSubscribedProviderIDs([15, 1899])
        let catalog = loadedCatalog()
        await catalog.setShelf(.popular([15, 1899]), to: [SampleTitles.matrix])
        let viewModel = viewModel(catalog)
        viewModel.filter = .myServices
        await viewModel.load()

        #expect(viewModel.visibleShelves == [.popularOnStreaming])
        #expect(viewModel.title(for: .popularOnStreaming) == "Popular on my services")
        #expect(viewModel.content(for: .popularOnStreaming) == .loaded([SampleTitles.matrix]))
        #expect(await catalog.calls == [.popular([15, 1899])])
    }

    @Test("My Services with no services chosen asks for nothing and says what to do")
    func myServicesWithNoneChosen() async {
        let catalog = loadedCatalog()
        let viewModel = viewModel(catalog)
        viewModel.filter = .myServices
        await viewModel.load()

        #expect(viewModel.content(for: .popularOnStreaming) == .empty)
        #expect(
            viewModel.emptyMessage(for: .popularOnStreaming)
                == "Pick the services you subscribe to in Settings.")
        // It does not fall back to every service.
        #expect(await catalog.calls.isEmpty)
    }

    @Test("A change to the household's services is picked up on the next load")
    func servicesChange() async throws {
        let catalog = loadedCatalog()
        await catalog.setShelf(.popular([337]), to: [SampleTitles.undated])
        let viewModel = viewModel(catalog)
        viewModel.filter = .myServices
        await viewModel.load()
        #expect(viewModel.content(for: .popularOnStreaming) == .empty)

        try fixture.store.setSubscribedProviderIDs([337])
        await viewModel.load()

        #expect(viewModel.content(for: .popularOnStreaming) == .loaded([SampleTitles.undated]))
    }

    @Test("A newly selected filter shows placeholders until its titles arrive")
    func filterStartsLoading() async throws {
        let catalog = loadedCatalog()
        let viewModel = viewModel(catalog)
        await viewModel.load()

        viewModel.filter = .service(try netflix)

        // Not the titles of the filter before it.
        #expect(viewModel.content(for: .popularOnStreaming) == .loading)
    }

    @Test("Going back to a filter within the hour does not fetch again")
    func filtersAreKept() async throws {
        let catalog = loadedCatalog()
        let viewModel = viewModel(catalog)
        await viewModel.load()
        viewModel.filter = .service(try netflix)
        await viewModel.load()
        viewModel.filter = .all
        await viewModel.load()
        viewModel.filter = .service(try netflix)
        await viewModel.load()

        #expect(await catalog.calls.count == 5)
        #expect(await catalog.count(of: .popular([8, 175, 1796])) == 1)
        #expect(
            viewModel.content(for: .popularOnStreaming)
                == .loaded([SampleTitles.breakingBad, SampleTitles.reloaded]))
    }

    @Test("A filtered shelf that fails offers a retry, and the retry asks for that service")
    func filteredShelfFails() async throws {
        let catalog = loadedCatalog()
        await catalog.fail(.popular([8, 175, 1796]))
        let viewModel = viewModel(catalog)
        viewModel.filter = .service(try netflix)
        await viewModel.load()
        #expect(viewModel.content(for: .popularOnStreaming) == .failed)

        await catalog.stopFailing(.popular([8, 175, 1796]))
        await viewModel.retry(.popularOnStreaming)

        #expect(
            viewModel.content(for: .popularOnStreaming)
                == .loaded([SampleTitles.breakingBad, SampleTitles.reloaded]))
        #expect(await catalog.count(of: .popular([8, 175, 1796])) == 2)
    }

    @Test("A service with nothing popular says so")
    func filteredShelfEmpty() async throws {
        let catalog = loadedCatalog()
        await catalog.setShelf(.popular([8, 175, 1796]), to: [])
        let viewModel = viewModel(catalog)
        viewModel.filter = .service(try netflix)
        await viewModel.load()

        #expect(viewModel.content(for: .popularOnStreaming) == .empty)
        #expect(
            viewModel.emptyMessage(for: .popularOnStreaming) == "Nothing to show here right now.")
    }

    // MARK: Decade

    @Test("The decades run from the newest back to everything before 1960")
    func decades() {
        #expect(
            Decade.allCases.map(\.title)
                == ["2020s", "2010s", "2000s", "90s", "80s", "70s", "60s", "Older"])
        #expect(Decade.eighties.firstYear == 1980)
        #expect(Decade.eighties.lastYear == 1989)
        #expect(Decade.older.firstYear == nil)
        #expect(Decade.older.lastYear == 1959)
        #expect(Decade.eighties.contains(year: 1980) && Decade.eighties.contains(year: 1989))
        #expect(!Decade.eighties.contains(year: 1979) && !Decade.eighties.contains(year: 1990))
        #expect(Decade.older.contains(year: 1927) && !Decade.older.contains(year: 1960))
        // Every year belongs to exactly one decade.
        for year in 1900...2029 {
            #expect(Decade.allCases.count { $0.contains(year: year) } == 1)
        }
    }

    @Test("Older titles and TV shows need fewer votes to be listed")
    func minimumVotes() {
        #expect(Decade.twenties.minimumVotes(for: .movie) == 1_000)
        #expect(Decade.aughts.minimumVotes(for: .tv) == 300)
        #expect(Decade.eighties.minimumVotes(for: .movie) == 300)
        #expect(Decade.eighties.minimumVotes(for: .tv) == 100)
        #expect(Decade.sixties.minimumVotes(for: .tv) == 25)
        #expect(Decade.older.minimumVotes(for: .movie) == 300)
        for decade in Decade.allCases {
            #expect(decade.minimumVotes(for: .tv) < decade.minimumVotes(for: .movie))
        }
    }

    private func decadeCatalog() -> FakeBrowseCatalog {
        FakeBrowseCatalog(
            popular: [SampleTitles.breakingBad],
            topRatedMovies: [SampleTitles.matrix, SampleTitles.reloaded],
            topRatedShows: [SampleTitles.breakingBad])
    }

    @Test("The genre shelves, in order, and TMDB's numbers for each")
    func genres() {
        #expect(
            Genre.allCases.map(\.title) == [
                "Comedy", "Drama", "Crime", "Sci-Fi & Fantasy", "Action & Adventure", "Animation",
            ])
        #expect(DiscoverShelf.ofADecade == Genre.allCases.map(DiscoverShelf.topRated))
        #expect(DiscoverShelf.topRated(.sciFiFantasy).id == "topRated-sciFiFantasy")
        #expect(DiscoverShelf.popularOnStreaming.id == "popularOnStreaming")
        #expect(Genre.comedy.tmdbGenreIDs(for: .movie) == [35])
        #expect(Genre.comedy.tmdbGenreIDs(for: .tv) == [35])
        // TV has one genre where movies have two.
        #expect(Genre.sciFiFantasy.tmdbGenreIDs(for: .tv) == [10765])
        #expect(Genre.sciFiFantasy.tmdbGenreIDs(for: .movie) == [878, 14])
        #expect(Genre.actionAdventure.tmdbGenreIDs(for: .tv) == [10759])
        #expect(Genre.actionAdventure.tmdbGenreIDs(for: .movie) == [28, 12])
        #expect(Genre.animation.tmdbGenreIDs(for: .tv) == [16])
    }

    @Test("A decade shows a shelf for each genre, of TV shows to begin with")
    func decadeShelves() async {
        let catalog = decadeCatalog()
        let viewModel = viewModel(catalog)
        viewModel.decade = .eighties
        await viewModel.load()

        #expect(viewModel.kind == .tv)
        #expect(viewModel.visibleShelves == DiscoverShelf.ofADecade)
        #expect(viewModel.decadeNotice == nil)
        #expect(viewModel.title(for: .topRated(.comedy)) == "Comedy")
        #expect(viewModel.title(for: .topRated(.sciFiFantasy)) == "Sci-Fi & Fantasy")
        #expect(viewModel.spokenTitle(for: .topRated(.comedy)) == "Comedy, 80s TV shows")
        for shelf in DiscoverShelf.ofADecade {
            #expect(viewModel.content(for: shelf) == .loaded([SampleTitles.breakingBad]))
        }
        // One request for each genre, on any subscription service, and no
        // other shelf is asked for.
        #expect(
            await Set(catalog.calls)
                == Set(Genre.allCases.map { .topRated(.tv, $0, .eighties, []) }))
        #expect(await catalog.calls.count == 6)
    }

    @Test("Switching to movies shows the decade's movies in the same genres")
    func decadeMovies() async {
        let catalog = decadeCatalog()
        let viewModel = viewModel(catalog)
        viewModel.decade = .older
        viewModel.kind = .movie
        await viewModel.load()

        #expect(viewModel.visibleShelves == DiscoverShelf.ofADecade)
        #expect(
            viewModel.content(for: .topRated(.drama))
                == .loaded([SampleTitles.matrix, SampleTitles.reloaded]))
        #expect(viewModel.spokenTitle(for: .topRated(.drama)) == "Drama, movies before 1960")
        #expect(
            await Set(catalog.calls)
                == Set(Genre.allCases.map { .topRated(.movie, $0, .older, []) }))
    }

    @Test("A decade and a service apply together")
    func decadeAndService() async throws {
        let catalog = decadeCatalog()
        await catalog.setShelf(
            .topRated(.tv, .crime, .nineties, [8, 175, 1796]), to: [SampleTitles.undated])
        let viewModel = viewModel(catalog)
        viewModel.decade = .nineties
        viewModel.filter = .service(try netflix)
        await viewModel.load()

        #expect(viewModel.content(for: .topRated(.crime)) == .loaded([SampleTitles.undated]))
        #expect(
            await Set(catalog.calls)
                == Set(Genre.allCases.map { .topRated(.tv, $0, .nineties, [8, 175, 1796]) }))
    }

    @Test("A decade under My Services looks on the household's services")
    func decadeAndMyServices() async throws {
        try fixture.store.setSubscribedProviderIDs([15])
        let catalog = decadeCatalog()
        let viewModel = viewModel(catalog)
        viewModel.decade = .seventies
        viewModel.filter = .myServices
        await viewModel.load()

        #expect(
            await Set(catalog.calls)
                == Set(Genre.allCases.map { .topRated(.tv, $0, .seventies, [15]) }))
    }

    @Test("A genre with nothing in the decade has no shelf")
    func emptyGenresAreHidden() async {
        let catalog = decadeCatalog()
        await catalog.setShelf(.topRated(.tv, .crime, .sixties, []), to: [])
        await catalog.setShelf(.topRated(.tv, .animation, .sixties, []), to: [])
        let viewModel = viewModel(catalog)
        viewModel.decade = .sixties

        // Every genre has placeholders until its answer arrives.
        #expect(viewModel.visibleShelves == DiscoverShelf.ofADecade)
        await viewModel.load()

        #expect(
            viewModel.visibleShelves == [
                .topRated(.comedy), .topRated(.drama), .topRated(.sciFiFantasy),
                .topRated(.actionAdventure),
            ])
        #expect(viewModel.decadeNotice == nil)
    }

    @Test("A decade with nothing at all says so in place of its shelves")
    func emptyDecade() async {
        let catalog = FakeBrowseCatalog(topRatedMovies: [SampleTitles.matrix])
        let viewModel = viewModel(catalog)
        viewModel.decade = .eighties
        await viewModel.load()

        #expect(viewModel.visibleShelves.isEmpty)
        #expect(
            viewModel.decadeNotice
                == "Nothing from this decade here. Try another service, or movies in place of TV shows."
        )

        // There are movies.
        viewModel.kind = .movie
        await viewModel.load()
        #expect(viewModel.visibleShelves == DiscoverShelf.ofADecade)
        #expect(viewModel.decadeNotice == nil)
    }

    @Test("A decade under My Services with no services chosen asks for nothing")
    func decadeWithNoServicesChosen() async {
        let catalog = decadeCatalog()
        let viewModel = viewModel(catalog)
        viewModel.decade = .seventies
        viewModel.filter = .myServices
        await viewModel.load()

        #expect(viewModel.visibleShelves.isEmpty)
        #expect(viewModel.decadeNotice == "Pick the services you subscribe to in Settings.")
        #expect(await catalog.calls.isEmpty)
    }

    @Test("With no decade there is never a notice")
    func noNoticeWithoutADecade() async {
        let viewModel = viewModel(FakeBrowseCatalog())
        viewModel.filter = .myServices
        await viewModel.load()
        // The popular shelf carries the message itself.
        #expect(viewModel.decadeNotice == nil)
        #expect(viewModel.visibleShelves == [.popularOnStreaming])
    }

    @Test("Going back to Any brings the usual shelves back")
    func decadeCleared() async {
        let catalog = decadeCatalog()
        let viewModel = viewModel(catalog)
        await viewModel.load()
        viewModel.decade = .eighties
        await viewModel.load()
        viewModel.decade = nil
        await viewModel.load()

        #expect(viewModel.visibleShelves == DiscoverShelf.standard)
        #expect(viewModel.title(for: .popularOnStreaming) == "Popular on streaming")
        #expect(viewModel.content(for: .popularOnStreaming) == .loaded([SampleTitles.breakingBad]))
        // Four shelves, six for the decade, and nothing fetched twice.
        #expect(await catalog.calls.count == 10)
    }

    @Test("Each decade and kind is fetched once, and another starts with placeholders")
    func decadesAreKept() async {
        let catalog = decadeCatalog()
        let viewModel = viewModel(catalog)
        viewModel.decade = .eighties
        await viewModel.load()

        viewModel.decade = .seventies
        #expect(viewModel.content(for: .topRated(.comedy)) == .loading)
        await viewModel.load()
        viewModel.kind = .movie
        #expect(viewModel.content(for: .topRated(.comedy)) == .loading)
        await viewModel.load()
        viewModel.kind = .tv
        viewModel.decade = .eighties
        await viewModel.load()

        #expect(await catalog.calls.count == 18)
        #expect(await catalog.count(of: .topRated(.tv, .comedy, .eighties, [])) == 1)
    }

    @Test("An empty genre is asked for again once it is stale")
    func emptyGenreRefreshes() async {
        let clock = TestClock()
        let catalog = decadeCatalog()
        await catalog.setShelf(.topRated(.tv, .crime, .eighties, []), to: [])
        let viewModel = viewModel(catalog, clock: clock)
        viewModel.decade = .eighties
        await viewModel.load()
        #expect(!viewModel.visibleShelves.contains(.topRated(.crime)))

        await catalog.setShelf(.topRated(.tv, .crime, .eighties, []), to: [SampleTitles.undated])
        clock.advance(by: DiscoverViewModel.refreshInterval)
        await viewModel.load()

        #expect(viewModel.content(for: .topRated(.crime)) == .loaded([SampleTitles.undated]))
        #expect(viewModel.visibleShelves == DiscoverShelf.ofADecade)
    }

    @Test("One genre can fail and be retried on its own")
    func decadeShelfFails() async {
        let catalog = decadeCatalog()
        await catalog.fail(.topRated(.tv, .drama, .sixties, []))
        let viewModel = viewModel(catalog)
        viewModel.decade = .sixties
        await viewModel.load()

        // A failed shelf stays on screen, with its retry.
        #expect(viewModel.content(for: .topRated(.drama)) == .failed)
        #expect(viewModel.visibleShelves == DiscoverShelf.ofADecade)
        #expect(viewModel.content(for: .topRated(.comedy)) == .loaded([SampleTitles.breakingBad]))

        await catalog.stopFailing(.topRated(.tv, .drama, .sixties, []))
        await viewModel.retry(.topRated(.drama))
        #expect(viewModel.content(for: .topRated(.drama)) == .loaded([SampleTitles.breakingBad]))
        #expect(await catalog.count(of: .topRated(.tv, .comedy, .sixties, [])) == 1)
    }

    // MARK: Failure

    @Test("One failed shelf does not hold up the others")
    func oneShelfFails() async {
        let catalog = loadedCatalog()
        await catalog.fail(.nowPlaying)
        let viewModel = viewModel(catalog)
        await viewModel.load()

        #expect(viewModel.content(for: .nowPlaying) == .failed)
        #expect(viewModel.content(for: .comingSoon) == .loaded([SampleTitles.undated]))
    }

    @Test("Retry loads a failed shelf, and only that shelf")
    func retry() async {
        let catalog = loadedCatalog()
        await catalog.fail(.nowPlaying)
        let viewModel = viewModel(catalog)
        await viewModel.load()
        await catalog.stopFailing(.nowPlaying)

        await viewModel.retry(.nowPlaying)

        #expect(viewModel.content(for: .nowPlaying) == .loaded([SampleTitles.reloaded]))
        #expect(await catalog.count(of: .nowPlaying) == 2)
        #expect(await catalog.count(of: .trending) == 1)
    }

    @Test("Retry does nothing for a shelf that has not failed")
    func retryIgnoredWhenLoaded() async {
        let catalog = loadedCatalog()
        let viewModel = viewModel(catalog)
        await viewModel.load()
        await viewModel.retry(.trending)
        #expect(await catalog.count(of: .trending) == 1)
    }

    @Test("Coming back to the screen tries a failed shelf again")
    func loadRetriesFailures() async {
        let catalog = loadedCatalog()
        await catalog.fail(.trending)
        let viewModel = viewModel(catalog)
        await viewModel.load()
        await catalog.stopFailing(.trending)

        await viewModel.load()

        #expect(
            viewModel.content(for: .trending)
                == .loaded([SampleTitles.matrix, SampleTitles.breakingBad]))
        #expect(await catalog.count(of: .nowPlaying) == 1)
    }

    // MARK: Freshness

    @Test("Coming back within the hour does not fetch again")
    func freshShelvesAreKept() async {
        let clock = TestClock()
        let catalog = loadedCatalog()
        let viewModel = viewModel(catalog, clock: clock)
        await viewModel.load()
        clock.advance(by: DiscoverViewModel.refreshInterval - 1)
        await viewModel.load()
        #expect(await catalog.calls.count == 4)
    }

    @Test("After an hour the shelves are fetched again")
    func staleShelvesRefresh() async {
        let clock = TestClock()
        let catalog = loadedCatalog()
        let viewModel = viewModel(catalog, clock: clock)
        await viewModel.load()
        await catalog.setShelf(.trending, to: [SampleTitles.reloaded])
        clock.advance(by: DiscoverViewModel.refreshInterval)

        await viewModel.load()

        #expect(viewModel.content(for: .trending) == .loaded([SampleTitles.reloaded]))
        #expect(await catalog.calls.count == 8)
    }

    @Test("A failed refresh keeps the titles already on the shelf")
    func failedRefreshKeepsTitles() async {
        let clock = TestClock()
        let catalog = loadedCatalog()
        let viewModel = viewModel(catalog, clock: clock)
        await viewModel.load()
        await catalog.fail(.trending)
        clock.advance(by: DiscoverViewModel.refreshInterval)

        await viewModel.load()

        #expect(
            viewModel.content(for: .trending)
                == .loaded([SampleTitles.matrix, SampleTitles.breakingBad]))
    }

    @Test("Two loads at once fetch each shelf once")
    func overlappingLoads() async {
        let catalog = loadedCatalog()
        let viewModel = viewModel(catalog)
        let first = Task { await viewModel.load() }
        let second = Task { await viewModel.load() }
        await first.value
        await second.value
        #expect(await catalog.calls.count == 4)
    }

    // MARK: Adding

    @Test("Selecting a title adds it to the watchlist")
    func add() throws {
        let viewModel = viewModel(FakeBrowseCatalog())
        viewModel.add(SampleTitles.matrix)

        let entry = try #require(try fixture.store.entry(tmdbID: 603, mediaType: .movie))
        #expect(entry.title == "The Matrix")
        #expect(entry.posterPath == "/matrix.jpg")
        #expect(!entry.isWatched)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("Selecting a title already on the list changes nothing and is not an error")
    func addTwice() throws {
        let viewModel = viewModel(FakeBrowseCatalog())
        viewModel.add(SampleTitles.matrix)
        viewModel.add(SampleTitles.matrix)
        #expect(try fixture.savedEntryCount() == 1)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("A movie and a TV show with the same number are both added")
    func addSameNumber() throws {
        let viewModel = viewModel(FakeBrowseCatalog())
        viewModel.add(SampleTitles.matrix)
        viewModel.add(SampleTitles.tv603)
        #expect(try fixture.savedEntryCount() == 2)
    }

    @Test("A failed add shows a plain message with no internal detail")
    func failedAdd() {
        let viewModel = DiscoverViewModel(
            store: FailingWatchlistStore(), catalog: FakeBrowseCatalog())
        viewModel.add(SampleTitles.matrix)

        let message = viewModel.errorMessage
        #expect(message == "That title could not be added. Try again.")
        #expect(message?.contains("sqlite") == false)

        viewModel.dismissError()
        #expect(viewModel.errorMessage == nil)
    }

    @Test("A successful add clears an earlier error")
    func successClearsError() {
        let failing = DiscoverViewModel(
            store: FailingWatchlistStore(), catalog: FakeBrowseCatalog())
        failing.add(SampleTitles.matrix)
        #expect(failing.errorMessage != nil)

        let viewModel = viewModel(FakeBrowseCatalog())
        viewModel.add(SampleTitles.matrix)
        #expect(viewModel.errorMessage == nil)
    }

    // MARK: Cards

    @Test("Titles on the list are found by number and kind together")
    func titlesOnList() throws {
        let viewModel = viewModel(FakeBrowseCatalog())
        viewModel.add(SampleTitles.matrix)
        let other = try fixture.store(forList: "guest").add(
            tmdbID: 1396, mediaType: .tv, title: "Breaking Bad", posterPath: nil)
        let entries = try fixture.store.entries() + [other]

        let onList = viewModel.titleIDsOnList(entries)

        #expect(onList == ["movie/603"])
        #expect(onList.contains(SampleTitles.matrix.id))
        #expect(!onList.contains(SampleTitles.tv603.id))
        // On another list, so not on this one.
        #expect(!onList.contains(SampleTitles.breakingBad.id))
    }

    @Test("Card text")
    func cardText() {
        let viewModel = viewModel(FakeBrowseCatalog())

        #expect(viewModel.caption(for: SampleTitles.matrix) == "Movie · 1999")
        #expect(viewModel.caption(for: SampleTitles.breakingBad) == "TV Show · 2008")
        #expect(viewModel.caption(for: SampleTitles.undated) == "TV Show")

        #expect(viewModel.stub(isOnList: true) == "On your list")
        #expect(viewModel.stub(isOnList: false) == nil)
        #expect(viewModel.note(isOnList: false) == "press to add")
        #expect(viewModel.note(isOnList: true) == nil)
    }

    @Test("VoiceOver text says what the card is and what selecting it does")
    func accessibilityText() {
        let viewModel = viewModel(FakeBrowseCatalog())

        #expect(
            viewModel.accessibilityLabel(for: SampleTitles.matrix, isOnList: false)
                == "The Matrix, movie, 1999, not on your list")
        #expect(
            viewModel.accessibilityLabel(for: SampleTitles.undated, isOnList: true)
                == "Untitled Project, TV show, on your list")
        #expect(viewModel.accessibilityHint(isOnList: false) == "Adds it to your watchlist.")
        #expect(viewModel.accessibilityHint(isOnList: true) == "Opens its details.")
        // Selecting adds a title that can be added, and opens one that cannot.
        #expect(viewModel.selectionAction(isOnList: false) == .add)
        #expect(viewModel.selectionAction(isOnList: true) == .openDetail)
    }

    // MARK: Scores

    @Test("The focused card shows its scores once they are known")
    func captionShowsScores() async {
        let source = FakeTitleScoreSource(["movie/603": SampleScores.matrix])
        let board = ScoreBoard(source: source, pause: .zero)
        let viewModel = DiscoverViewModel(
            store: fixture.store, catalog: FakeBrowseCatalog(), scoreBoard: board)
        #expect(viewModel.caption(for: SampleTitles.matrix) == "Movie · 1999")
        #expect(viewModel.spokenScores(for: SampleTitles.matrix) == nil)

        await viewModel.loadScores(for: SampleTitles.matrix)

        #expect(viewModel.caption(for: SampleTitles.matrix) == "IMDb 8.7 · RT 83%")
        #expect(
            viewModel.spokenScores(for: SampleTitles.matrix)
                == "IMDb 8.7, Rotten Tomatoes 83 percent")
        // Another title is unaffected, including one sharing the number.
        #expect(viewModel.caption(for: SampleTitles.tv603) == "TV Show")
    }

    @Test("A title with no scores keeps its plain caption")
    func captionWithoutScores() async {
        let board = ScoreBoard(source: FakeTitleScoreSource(), pause: .zero)
        let viewModel = DiscoverViewModel(
            store: fixture.store, catalog: FakeBrowseCatalog(), scoreBoard: board)
        await viewModel.loadScores(for: SampleTitles.breakingBad)
        #expect(viewModel.caption(for: SampleTitles.breakingBad) == "TV Show · 2008")
        #expect(viewModel.spokenScores(for: SampleTitles.breakingBad) == nil)
    }

    @Test("Scores fetched on one screen are known on the others")
    func scoresAreShared() async {
        let source = FakeTitleScoreSource(["movie/603": SampleScores.matrix])
        let board = ScoreBoard(source: source, pause: .zero)
        let discover = DiscoverViewModel(
            store: fixture.store, catalog: FakeBrowseCatalog(), scoreBoard: board)
        let search = SearchViewModel(
            store: fixture.store, catalog: FakeBrowseCatalog(),
            recents: InMemoryRecentSearchStore(), scoreBoard: board)
        let watchlist = WatchlistViewModel(
            store: fixture.store, catalog: FakeBrowseCatalog(), scoreBoard: board)

        await discover.loadScores(for: SampleTitles.matrix)
        await search.loadScores(for: SampleTitles.matrix)
        discover.add(SampleTitles.matrix)
        let entry = try? fixture.store.entry(tmdbID: 603, mediaType: .movie)

        #expect(search.caption(for: SampleTitles.matrix) == "IMDb 8.7 · RT 83%")
        #expect(entry.map { watchlist.caption(for: $0) } == "IMDb 8.7 · RT 83%")
        #expect(await source.requests.count == 1)
    }
}
