import Foundation
import SwiftData
import Testing

@testable import PenciledInCore

/// A catalog that answers detail requests from a table, records what was
/// asked, and can be told to fail.
actor FakeDetailCatalog: TitleCatalog {
    private let details: [String: TitleDetail]
    private var isFailing = false
    private(set) var detailRequests: [String] = []

    init(_ details: [TitleDetail] = []) {
        self.details = Dictionary(uniqueKeysWithValues: details.map { ($0.summary.id, $0) })
    }

    func fail() { isFailing = true }
    func stopFailing() { isFailing = false }

    func detail(tmdbID: Int, mediaType: MediaType) async throws -> TitleDetail {
        let key = "\(mediaType.rawValue)/\(tmdbID)"
        detailRequests.append(key)
        await Task.yield()
        if isFailing { throw TitleCatalogError.unavailable }
        guard let detail = details[key] else { throw TitleCatalogError.notFound }
        return detail
    }

    func search(_ query: String) async throws -> [TitleSummary] { [] }
    func trendingThisWeek() async throws -> [TitleSummary] { [] }
    func popularOnStreaming(providerIDs: Set<Int>) async throws -> [TitleSummary] { [] }
    func topRated(
        _ mediaType: MediaType, genre: Genre, in decade: Decade, providerIDs: Set<Int>
    ) async throws -> [TitleSummary] { [] }
    func nowPlaying() async throws -> [TitleSummary] { [] }
    func upcoming() async throws -> [TitleSummary] { [] }
    func availability(tmdbID: Int, mediaType: MediaType) async throws -> WatchAvailability {
        .none
    }
    func imdbID(tmdbID: Int, mediaType: MediaType) async throws -> String? { nil }
}

enum SampleDetails {
    static let netflix = WatchProvider(id: 8, name: "Netflix")
    static let max = WatchProvider(id: 1899, name: "Max")
    static let hulu = WatchProvider(id: 15, name: "Hulu")
    static let pluto = WatchProvider(id: 300, name: "Pluto TV")
    static let apple = WatchProvider(id: 2, name: "Apple TV")
    static let amazon = WatchProvider(id: 10, name: "Amazon Video")

    static let matrix = TitleDetail(
        summary: TitleSummary(
            tmdbID: 603, mediaType: .movie, title: "The Matrix",
            overview: "A hacker learns what the world really is.",
            posterPath: "/matrix-new.jpg", backdropPath: "/matrix-backdrop.jpg",
            releaseYear: 1999),
        genres: ["Action", "Science Fiction", "Thriller", "Adventure"],
        runtimeMinutes: 136,
        imdbID: "tt0133093",
        logoPath: "/matrix-logo.png",
        cast: (1...8).map { CastMember(id: $0, name: "Actor \($0)") },
        trailer: Trailer(name: "Trailer", youTubeKey: "vKQi3bBA1y8"),
        availability: WatchAvailability(
            subscription: [hulu, max, netflix], free: [pluto], rent: [apple, amazon],
            buy: [amazon, apple]))

    static let breakingBad = TitleDetail(
        summary: TitleSummary(
            tmdbID: 1396, mediaType: .tv, title: "Breaking Bad", releaseYear: 2008),
        genres: ["Drama"], runtimeMinutes: 47, numberOfSeasons: 5)
}

@MainActor
@Suite("Detail view model")
struct DetailViewModelTests {
    let fixture: StoreFixture
    let catalog = FakeDetailCatalog([SampleDetails.matrix, SampleDetails.breakingBad])
    let scores = FakeTitleScoreSource(["movie/603": SampleScores.matrix])
    let opener = FakeLinkOpener()
    var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    init() throws {
        fixture = try StoreFixture()
    }

    func makeViewModel(
        _ title: TitleSummary = SampleTitles.matrix,
        links: FakeStreamingLinkProvider = FakeStreamingLinkProvider(),
        store: (any WatchlistStore)? = nil,
        opener: FakeLinkOpener? = nil
    ) -> DetailViewModel {
        let clock = fixture.clock
        return DetailViewModel(
            title: title,
            store: store ?? fixture.store,
            catalog: catalog,
            scoreBoard: ScoreBoard(source: scores),
            streamingLinks: links,
            launcher: WatchLinkLauncher(opener: opener ?? self.opener),
            now: { clock.now },
            calendar: calendar,
            locale: Locale(identifier: "en_US"))
    }

    func matrixLinks() throws -> FakeStreamingLinkProvider {
        FakeStreamingLinkProvider([
            "movie/603": [
                try sampleOption(
                    "netflix", .subscription, link: "https://www.netflix.com/title/20557937"),
                try sampleOption("hbo", .subscription, link: "https://play.max.com/movie/abc"),
                try sampleOption("apple", .rent),
            ]
        ])
    }

    // MARK: Loading

    @Test("Before loading, the screen shows what was known when it opened")
    func beforeLoading() {
        let viewModel = makeViewModel()
        #expect(viewModel.content == .loading)
        #expect(viewModel.displayTitle == "The Matrix")
        #expect(viewModel.metadataLine == "1999 · Movie")
        #expect(viewModel.scoreLines.isEmpty)
        #expect(viewModel.whereToWatch.isEmpty)
        #expect(viewModel.cast.isEmpty)
        #expect(viewModel.watchButtonTitle == nil)
        #expect(!viewModel.hasTrailer)
        #expect(viewModel.logoPath == nil)
    }

    @Test("Loading fetches details, scores and links, each once")
    func loads() async throws {
        let links = try matrixLinks()
        let viewModel = makeViewModel(links: links)
        await viewModel.load()
        await viewModel.load()

        #expect(viewModel.content == .loaded(SampleDetails.matrix))
        #expect(await catalog.detailRequests == ["movie/603"])
        #expect(await scores.requests == ["movie/603"])
        #expect(await links.requests == ["movie/603"])
        #expect(viewModel.logoPath == "/matrix-logo.png")
        #expect(viewModel.backdropPath == "/matrix-backdrop.jpg")
        #expect(viewModel.synopsis == "A hacker learns what the world really is.")
    }

    @Test("A failed load offers a retry, and the retry loads")
    func retry() async {
        await catalog.fail()
        let viewModel = makeViewModel()
        await viewModel.load()
        #expect(viewModel.content == .failed)
        #expect(viewModel.detail == nil)
        // What was already known is still shown.
        #expect(viewModel.displayTitle == "The Matrix")

        await catalog.stopFailing()
        await viewModel.retry()
        #expect(viewModel.content == .loaded(SampleDetails.matrix))
    }

    @Test("Retry does nothing unless the load failed")
    func retryOnlyAfterFailure() async {
        let viewModel = makeViewModel()
        await viewModel.retry()
        #expect(viewModel.content == .loading)
        #expect(await catalog.detailRequests.isEmpty)
    }

    @Test("A title TMDB does not know shows the failed state")
    func unknownTitle() async {
        let viewModel = makeViewModel(SampleTitles.undated)
        await viewModel.load()
        #expect(viewModel.content == .failed)
    }

    @Test("Failed scores and links leave the details in place, and are tried again")
    func extrasFail() async throws {
        let links = try matrixLinks()
        await links.fail()
        await scores.fail()
        let viewModel = makeViewModel(links: links)
        await viewModel.load()

        #expect(viewModel.content == .loaded(SampleDetails.matrix))
        #expect(viewModel.scoreLines.isEmpty)
        #expect(viewModel.watchButtonTitle == nil)
        #expect(viewModel.errorMessage == nil)

        await links.stopFailing()
        await scores.stopFailing()
        await viewModel.load()
        #expect(viewModel.scoreLines.count == 3)
        #expect(viewModel.watchButtonTitle != nil)
        // The details were not fetched a second time.
        #expect(await catalog.detailRequests.count == 1)
    }

    // MARK: Text

    @Test("A movie's line has its year, running time and up to three genres")
    func movieMetadata() async {
        let viewModel = makeViewModel()
        await viewModel.load()
        #expect(
            viewModel.metadataLine == "1999 · Movie · 2h 16m · Action, Science Fiction, Thriller")
    }

    @Test("A show's line has its seasons, not an episode's running time")
    func showMetadata() async {
        let viewModel = makeViewModel(SampleTitles.breakingBad)
        await viewModel.load()
        #expect(viewModel.metadataLine == "2008 · TV Show · 5 Seasons · Drama")
    }

    @Test(
        "Running times",
        arguments: [
            (136, "2h 16m"), (128, "2h 08m"), (120, "2h 00m"), (45, "45m"), (60, "1h 00m"),
            (5, "5m"),
        ])
    func runtime(minutes: Int, expected: String) {
        #expect(DetailViewModel.runtimeText(minutes: minutes) == expected)
    }

    @Test("An unknown or impossible running time is left out", arguments: [nil, 0, -5, 100_000])
    func noRuntime(minutes: Int?) {
        #expect(DetailViewModel.runtimeText(minutes: minutes) == nil)
    }

    @Test("Each score the service returned has a stub, in a fixed order")
    func scoreLines() async {
        let viewModel = makeViewModel()
        await viewModel.load()
        #expect(viewModel.scoreLines.map(\.source) == ["IMDb", "Rotten Tomatoes", "Metacritic"])
        #expect(viewModel.scoreLines.map(\.value) == ["8.7", "83%", "73"])
    }

    @Test("A title with no scores has no stubs")
    func noScores() async {
        let viewModel = makeViewModel(SampleTitles.breakingBad)
        await viewModel.load()
        #expect(viewModel.scoreLines.isEmpty)
    }

    @Test("The cast is cut to what fits")
    func castLimit() async {
        let viewModel = makeViewModel()
        await viewModel.load()
        #expect(viewModel.cast.map(\.id) == [1, 2, 3, 4, 5])
    }

    @Test(
        "Initials",
        arguments: [
            ("Keanu Reeves", "KR"), ("Carrie-Anne Moss", "CM"), ("Zendaya", "Z"),
            ("laurence john fishburne", "LF"), ("  Hugo   Weaving ", "HW"), ("", ""),
        ])
    func initials(name: String, expected: String) {
        #expect(DetailViewModel.initials(of: name) == expected)
    }

    // MARK: Where to watch

    @Test("Services are grouped, rent and buy together without repeats, and cut to fit")
    func groups() async throws {
        try fixture.store.setSubscribedProviderIDs([1899])
        let viewModel = makeViewModel()
        await viewModel.load()
        let groups = viewModel.whereToWatch

        #expect(groups.map(\.label) == ["Subscription", "Free", "Rent or buy"])
        #expect(groups[0].services.map(\.name) == ["Hulu", "Max", "Netflix"])
        #expect(groups[1].services.map(\.name) == ["Pluto TV"])
        #expect(groups[2].services.map(\.name) == ["Apple TV", "Amazon Video"])
        // Only the household's service stands out.
        #expect(groups.flatMap(\.services).filter(\.isHighlighted).map(\.name) == ["Max"])
    }

    @Test("With none of the household's services, the first listed stands out")
    func firstHighlighted() async {
        let viewModel = makeViewModel()
        await viewModel.load()
        let highlighted = viewModel.whereToWatch.flatMap(\.services).filter(\.isHighlighted)
        #expect(highlighted.map(\.name) == ["Hulu"])
    }

    @Test("A title available nowhere has no groups")
    func nowhere() async {
        let viewModel = makeViewModel(SampleTitles.breakingBad)
        await viewModel.load()
        #expect(viewModel.whereToWatch.isEmpty)
    }

    // MARK: The list

    @Test("A title on the list has its entry and a penciled-in note")
    func onList() throws {
        let viewModel = makeViewModel()
        #expect(viewModel.entry(in: try fixture.store.entries()) == nil)

        // 1_800_000_000 is January 15, 2027.
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        try fixture.store.add(tmdbID: 603, mediaType: .tv, title: "Another 603", posterPath: nil)
        let found = try #require(viewModel.entry(in: try fixture.store.entries()))
        #expect(found === entry)
        #expect(viewModel.penciledInNote(for: entry) == "penciled in January 15")
    }

    @Test("The note carries the year when the title was added in another year")
    func noteWithYear() throws {
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        fixture.clock.advance(by: 366 * 24 * 60 * 60)
        #expect(makeViewModel().penciledInNote(for: entry) == "penciled in January 15, 2027")
    }

    @Test("An entry on another list is not this list's entry")
    func otherList() throws {
        try fixture.store(forList: "guest").add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        let all = try ModelContext(fixture.container).fetch(FetchDescriptor<WatchlistEntry>())
        #expect(all.count == 1)
        #expect(makeViewModel().entry(in: all) == nil)
    }

    @Test("Adding uses TMDB's current name and poster once they have arrived")
    func add() async throws {
        let viewModel = makeViewModel()
        await viewModel.load()
        viewModel.add()
        viewModel.add()

        let entries = try fixture.store.entries()
        #expect(entries.count == 1)
        #expect(entries.first?.posterPath == "/matrix-new.jpg")
        #expect(viewModel.errorMessage == nil)
    }

    @Test("Adding before the details arrive uses what was known")
    func addEarly() throws {
        makeViewModel().add()
        #expect(try fixture.store.entries().first?.posterPath == "/matrix.jpg")
    }

    @Test("Marking watched records the date, and marking again clears it")
    func toggleWatched() throws {
        let viewModel = makeViewModel()
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        #expect(viewModel.watchedActionTitle(for: entry) == "Mark Watched")

        viewModel.toggleWatched(entry)
        #expect(entry.isWatched)
        #expect(entry.dateWatched == fixture.clock.now)
        #expect(viewModel.watchedActionTitle(for: entry) == "Mark Unwatched")

        viewModel.toggleWatched(entry)
        #expect(!entry.isWatched)
        #expect(entry.dateWatched == nil)
    }

    @Test("Removing takes the title off the list")
    func remove() throws {
        let viewModel = makeViewModel()
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        #expect(viewModel.remove(entry))
        #expect(try fixture.store.entries().isEmpty)
    }

    @Test("A failed change shows a plain message with nothing from the underlying error")
    func failedChange() throws {
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        let viewModel = makeViewModel(store: FailingWatchlistStore())

        #expect(!viewModel.remove(entry))
        #expect(viewModel.errorMessage == "That change could not be saved. Try again.")
        viewModel.dismissError()
        #expect(viewModel.errorMessage == nil)

        viewModel.toggleWatched(entry)
        #expect(viewModel.errorMessage?.contains("sqlite") == false)
        viewModel.add()
        #expect(viewModel.errorMessage == "That title could not be added. Try again.")
    }

    // MARK: Watching

    @Test("The main button names a service the household has")
    func watchButton() async throws {
        try fixture.store.setSubscribedProviderIDs([1899])
        let viewModel = makeViewModel(links: try matrixLinks())
        await viewModel.load()
        #expect(viewModel.watchButtonTitle == "Watch on HBO Max")
    }

    @Test("With none of their services, the main button names the first included one")
    func watchButtonDefault() async throws {
        let viewModel = makeViewModel(links: try matrixLinks())
        await viewModel.load()
        #expect(viewModel.watchButtonTitle == "Go to Netflix")
    }

    // Netflix, above, ignores title links on Apple TV, so it too is "Go to".
    @Test("A service that gave no title link is a place to go, not a title to watch")
    func watchButtonWithoutTitleLink() async throws {
        let links = FakeStreamingLinkProvider([
            "movie/603": [try sampleOption("hbo", .subscription)]
        ])
        let viewModel = makeViewModel(links: links)
        await viewModel.load()
        #expect(viewModel.watchButtonTitle == "Go to HBO Max")
    }

    @Test("Watching opens the title's checked link")
    func watch() async throws {
        let viewModel = makeViewModel(links: try matrixLinks())
        await viewModel.load()
        await viewModel.watch()
        #expect(opener.opened.map(\.absoluteString) == ["https://www.netflix.com/title/20557937"])
        #expect(viewModel.errorMessage == nil)
    }

    @Test("When the title link cannot be opened, the app is opened and nothing is reported")
    func watchFallsBack() async throws {
        let opener = FakeLinkOpener { $0.scheme == "nflx" }
        let viewModel = makeViewModel(links: try matrixLinks(), opener: opener)
        await viewModel.load()
        await viewModel.watch()
        #expect(opener.opened.last?.absoluteString == "nflx://")
        #expect(viewModel.errorMessage == nil)
    }

    @Test("When nothing opens, the viewer is told which app to check")
    func watchFails() async throws {
        let opener = FakeLinkOpener { _ in false }
        let viewModel = makeViewModel(links: try matrixLinks(), opener: opener)
        await viewModel.load()
        await viewModel.watch()
        #expect(
            viewModel.errorMessage
                == "Netflix could not be opened. Check that its app is installed.")
    }

    @Test("With nowhere to watch, watching does nothing")
    func watchNothing() async {
        let viewModel = makeViewModel()
        await viewModel.load()
        await viewModel.watch()
        #expect(opener.opened.isEmpty)
    }

    // MARK: Trailer

    @Test("The trailer plays on YouTube, through the allow-list")
    func trailer() async {
        let viewModel = makeViewModel()
        await viewModel.load()
        #expect(viewModel.hasTrailer)
        await viewModel.playTrailer()
        #expect(
            opener.opened.map(\.absoluteString) == ["youtube://watch/vKQi3bBA1y8"])
    }

    @Test("When YouTube cannot play the trailer, the app is opened")
    func trailerFallsBack() async {
        let opener = FakeLinkOpener { $0.absoluteString == "youtube://" }
        let viewModel = makeViewModel(opener: opener)
        await viewModel.load()
        await viewModel.playTrailer()
        #expect(
            opener.opened.map(\.absoluteString) == ["youtube://watch/vKQi3bBA1y8", "youtube://"])
        #expect(viewModel.errorMessage == nil)
    }

    @Test("A title with no trailer has no trailer button, and playing does nothing")
    func noTrailer() async {
        let viewModel = makeViewModel(SampleTitles.breakingBad)
        await viewModel.load()
        #expect(!viewModel.hasTrailer)
        await viewModel.playTrailer()
        #expect(opener.opened.isEmpty)
    }
}

@Suite("Trailer links")
struct TrailerLinkTests {
    let allowList = StandardLinkAllowList()

    @Test("A trailer link is built from a plain video identifier")
    func built() throws {
        let link = try #require(allowList.trailerLink(youTubeKey: "vKQi3bBA1y8"))
        // The form the YouTube app plays on Apple TV.
        #expect(link.titleURL?.absoluteString == "youtube://watch/vKQi3bBA1y8")
        #expect(link.homeURL.absoluteString == "youtube://")
        #expect(link.service.name == "YouTube")
        #expect(allowList.permits(try #require(link.titleURL)))
        #expect(allowList.permits(link.homeURL))
    }

    @Test(
        "Anything but a plain identifier makes no link",
        arguments: [
            "", "abc", "vKQi3bBA1y8&list=evil", "vKQi3bBA1y8#x", "https://evil.example/",
            "../../etc", "vKQi3 bBA1y8", String(repeating: "a", count: 21),
        ])
    func refused(key: String) {
        #expect(allowList.trailerLink(youTubeKey: key) == nil)
    }

    @Test(
        "Other YouTube addresses are not permitted",
        arguments: [
            "https://www.youtube.com/watch?v=vKQi3bBA1y8&list=evil",
            "https://www.youtube.com/redirect?q=https://evil.example/",
            "https://www.youtube.com/", "https://youtube.com/watch?v=vKQi3bBA1y8",
            "http://www.youtube.com/watch?v=vKQi3bBA1y8", "youtube://evil",
            // The web form is no longer made, so it is no longer permitted.
            "https://www.youtube.com/watch?v=vKQi3bBA1y8",
            "youtube://watch/vKQi3bBA1y8/extra", "youtube://watch/vKQi3bBA1y8?list=evil",
            "youtube://watch/", "youtube://watch/abc", "youtube://search/vKQi3bBA1y8",
            "https://www.youtube.com.evil.example/watch?v=vKQi3bBA1y8",
        ])
    func notPermitted(text: String) throws {
        #expect(!allowList.permits(try #require(URL(string: text))))
    }

    @Test("YouTube is not offered as a place to watch a title")
    func notAStreamingService() {
        #expect(allowList.service(id: "youtube") == nil)
        #expect(allowList.watchLink(serviceID: "youtube", receivedLink: nil) == nil)
    }
}
