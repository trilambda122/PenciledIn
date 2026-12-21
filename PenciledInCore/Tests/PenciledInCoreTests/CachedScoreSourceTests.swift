import Foundation
import Testing

@testable import PenciledInCore

@Suite("Cached scores")
struct CachedScoreSourceTests {
    private let clock = SendableClock()
    private let storage = InMemoryScoreCacheStorage()
    private let catalog = FakeIdentifierCatalog([
        "movie/603": "tt0133093", "tv/1396": "tt0903747",
    ])
    private let provider = FakeScoreProvider([
        "tt0133093": SampleScores.matrix, "tt0903747": SampleScores.breakingBad,
    ])

    private func source(storage: (any ScoreCacheStorage)? = nil) -> CachedScoreSource {
        let clock = clock
        return CachedScoreSource(
            catalog: catalog, provider: provider, storage: storage ?? self.storage
        ) { clock.now }
    }

    // MARK: Fetching

    @Test("Scores are found through the title's IMDb identifier")
    func fetches() async {
        let source = source()
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == SampleScores.matrix)
        #expect(await source.scores(tmdbID: 1396, mediaType: .tv) == SampleScores.breakingBad)
        #expect(await catalog.lookups == ["movie/603", "tv/1396"])
        #expect(await provider.requests == ["tt0133093", "tt0903747"])
    }

    @Test("A movie and a TV show with the same number are different titles")
    func sameNumber() async {
        let source = source()
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == SampleScores.matrix)
        // TMDB has no IMDb page for TV show 603 here.
        #expect(await source.scores(tmdbID: 603, mediaType: .tv) == Scores.none)
    }

    @Test("A title with no IMDb page has no scores, and OMDb is not asked")
    func noIMDbPage() async {
        let source = source()
        #expect(await source.scores(tmdbID: 9, mediaType: .movie) == Scores.none)
        #expect(await provider.requests.isEmpty)
    }

    @Test("An impossible title number is not looked up")
    func invalidNumber() async {
        let source = source()
        #expect(await source.scores(tmdbID: 0, mediaType: .movie) == nil)
        #expect(await source.scores(tmdbID: -5, mediaType: .tv) == nil)
        #expect(await catalog.lookups.isEmpty)
    }

    // MARK: Caching

    @Test("A second ask within the day costs no request")
    func cached() async {
        let source = source()
        _ = await source.scores(tmdbID: 603, mediaType: .movie)
        clock.advance(by: CachedScoreSource.lifetime - 1)
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == SampleScores.matrix)
        #expect(await provider.requests.count == 1)
        #expect(await catalog.lookups.count == 1)
    }

    @Test("After a day the scores are fetched again, reusing the IMDb identifier")
    func expires() async {
        let source = source()
        _ = await source.scores(tmdbID: 603, mediaType: .movie)
        let updated = Scores(imdb: 8.8, rottenTomatoes: 84, metacritic: 73)
        await provider.setScores(updated, for: "tt0133093")
        clock.advance(by: CachedScoreSource.lifetime)

        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == updated)
        #expect(await provider.requests.count == 2)
        #expect(await catalog.lookups.count == 1)
    }

    @Test("\"No scores\" is cached too, then checked again after a day")
    func emptyIsCached() async {
        let source = source()
        _ = await source.scores(tmdbID: 9, mediaType: .movie)
        _ = await source.scores(tmdbID: 9, mediaType: .movie)
        #expect(await catalog.lookups.count == 1)

        clock.advance(by: CachedScoreSource.lifetime)
        _ = await source.scores(tmdbID: 9, mediaType: .movie)
        #expect(await catalog.lookups.count == 2)
    }

    @Test("Two asks at once share one fetch")
    func sharedFetch() async {
        let source = source()
        async let first = source.scores(tmdbID: 603, mediaType: .movie)
        async let second = source.scores(tmdbID: 603, mediaType: .movie)
        #expect(await first == SampleScores.matrix)
        #expect(await second == SampleScores.matrix)
        #expect(await provider.requests.count == 1)
    }

    @Test("Scores survive a relaunch")
    func persists() async {
        _ = await source().scores(tmdbID: 603, mediaType: .movie)

        let relaunched = source()
        #expect(await relaunched.scores(tmdbID: 603, mediaType: .movie) == SampleScores.matrix)
        #expect(await provider.requests.count == 1)
    }

    @Test("Only the newest titles are kept once the cache is full")
    func capacity() async throws {
        var entries: [String: CachedScoreSource.Entry] = [:]
        for number in 1...CachedScoreSource.capacity {
            entries["movie/\(number + 1000)"] = CachedScoreSource.Entry(
                imdbID: nil, scores: Scores(rottenTomatoes: 50),
                fetchedAt: clock.now.addingTimeInterval(Double(number - 10_000)))
        }
        let full = InMemoryScoreCacheStorage(
            try JSONEncoder().encode(CachedScoreSource.Saved(entries: entries)))
        let source = source(storage: full)

        _ = await source.scores(tmdbID: 603, mediaType: .movie)

        let saved = try JSONDecoder().decode(
            CachedScoreSource.Saved.self, from: try #require(full.load()))
        #expect(saved.entries.count == CachedScoreSource.capacity)
        #expect(saved.entries["movie/603"]?.scores == SampleScores.matrix)
        // The oldest made room.
        #expect(saved.entries["movie/1001"] == nil)
        #expect(saved.entries["movie/1002"] != nil)
    }

    // MARK: Failure

    @Test("A failed fetch with nothing cached gives nothing, and is tried again next time")
    func failure() async {
        await provider.fail()
        let source = source()
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == nil)

        await provider.stopFailing()
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == SampleScores.matrix)
        // The identifier was kept, so the retry did not ask TMDB again.
        #expect(await catalog.lookups.count == 1)
    }

    @Test("A failed refresh returns the last known scores")
    func staleOnFailure() async {
        let source = source()
        _ = await source.scores(tmdbID: 603, mediaType: .movie)
        clock.advance(by: CachedScoreSource.lifetime * 3)
        await provider.fail()

        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == SampleScores.matrix)
    }

    @Test("A failed identifier lookup gives nothing and OMDb is not asked")
    func identifierLookupFails() async {
        await catalog.fail()
        let source = source()
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == nil)
        #expect(await provider.requests.isEmpty)

        await catalog.stopFailing()
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == SampleScores.matrix)
    }

    // MARK: The daily budget

    private func storageWithRequests(_ count: Int) throws -> InMemoryScoreCacheStorage {
        // The clock starts at 1,800,000,000 seconds, which is 2027-01-15 UTC.
        InMemoryScoreCacheStorage(
            try JSONEncoder().encode(
                CachedScoreSource.Saved(day: "2027-01-15", requests: count)))
    }

    @Test("Requests stop at the daily budget, short of OMDb's limit")
    func budget() async throws {
        #expect(CachedScoreSource.dailyBudget < 1_000)
        let source = source(
            storage: try storageWithRequests(CachedScoreSource.dailyBudget - 1))

        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == SampleScores.matrix)
        // The budget is now spent.
        #expect(await source.scores(tmdbID: 1396, mediaType: .tv) == nil)
        #expect(await provider.requests == ["tt0133093"])
    }

    @Test("With the budget spent, cached scores are still returned")
    func budgetSpentUsesCache() async throws {
        let storage = try storageWithRequests(CachedScoreSource.dailyBudget - 1)
        let source = source(storage: storage)
        _ = await source.scores(tmdbID: 603, mediaType: .movie)
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == SampleScores.matrix)
    }

    @Test("The budget starts again the next day")
    func budgetResets() async throws {
        let source = source(storage: try storageWithRequests(CachedScoreSource.dailyBudget))
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == nil)

        clock.advance(by: 24 * 60 * 60)
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == SampleScores.matrix)
    }

    @Test("The count of the day's requests survives a relaunch")
    func budgetPersists() async throws {
        _ = await source().scores(tmdbID: 603, mediaType: .movie)
        let saved = try JSONDecoder().decode(
            CachedScoreSource.Saved.self, from: try #require(storage.load()))
        #expect(saved.requests == 1)
        #expect(saved.day == "2027-01-15")
    }

    @Test("A failed request still counts against the budget")
    func failuresCount() async throws {
        await provider.fail()
        _ = await source().scores(tmdbID: 603, mediaType: .movie)
        let saved = try JSONDecoder().decode(
            CachedScoreSource.Saved.self, from: try #require(storage.load()))
        #expect(saved.requests == 1)
    }

    // MARK: A damaged cache file

    @Test(
        "An unreadable cache file is treated as empty",
        arguments: [
            "", "not json", "[]", "null", #"{"entries": 7}"#, #"{"entries": {"movie/603": 1}}"#,
        ])
    func unreadable(contents: String) async {
        let source = source(storage: InMemoryScoreCacheStorage(Data(contents.utf8)))
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == SampleScores.matrix)
        #expect(await provider.requests.count == 1)
    }

    @Test("Edited entries cannot put an impossible score or a bad identifier to use")
    func editedEntries() async throws {
        let fetchedAt = clock.now.timeIntervalSinceReferenceDate
        let contents = """
            {"day": "2027-01-15", "requests": -50, "entries": {
              "movie/603": {"scores": {"imdb": 99, "rottenTomatoes": 5000}, "fetchedAt": \(fetchedAt)},
              "tv/1396": {"imdbID": "tt0903747&apikey=x", "fetchedAt": \(fetchedAt)},
              "../../etc": {"scores": {"imdb": 5}, "fetchedAt": \(fetchedAt)}
            }}
            """
        let source = source(storage: InMemoryScoreCacheStorage(Data(contents.utf8)))

        // The impossible scores were dropped as they were read.
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == Scores.none)
        // The bad identifier was dropped, so the real one was looked up.
        #expect(await source.scores(tmdbID: 1396, mediaType: .tv) == SampleScores.breakingBad)
        #expect(await provider.requests == ["tt0903747"])
    }

    @Test("Scores dated in the future are not trusted")
    func futureDate() async throws {
        let entry = CachedScoreSource.Entry(
            imdbID: "tt0133093", scores: Scores(imdb: 1.0),
            fetchedAt: clock.now.addingTimeInterval(10 * 24 * 60 * 60))
        let storage = InMemoryScoreCacheStorage(
            try JSONEncoder().encode(CachedScoreSource.Saved(entries: ["movie/603": entry])))
        let source = source(storage: storage)
        #expect(await source.scores(tmdbID: 603, mediaType: .movie) == SampleScores.matrix)
    }

    // MARK: The file on disk

    @Test("The file storage saves and loads, and a missing file is no cache")
    func fileStorage() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "PenciledInTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = FileScoreCacheStorage(fileURL: directory.appending(path: "scores.json"))

        #expect(storage.load() == nil)
        storage.save(Data("hello".utf8))
        #expect(storage.load() == Data("hello".utf8))
    }

    @Test("An oversized cache file is not read")
    func oversizedFile() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "PenciledInTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "scores.json")
        try Data(count: 1_000_001).write(to: url)
        #expect(FileScoreCacheStorage(fileURL: url).load() == nil)
    }

    @Test("Nothing secret is written to the cache")
    func noSecretsOnDisk() async throws {
        let transport = FakeHTTPTransport(.response(status: 200, body: try Fixture.omdb("movie")))
        let clock = clock
        let source = CachedScoreSource(
            catalog: catalog,
            provider: OMDbScoreProvider(apiKey: testOMDbKey, transport: transport),
            storage: storage
        ) { clock.now }
        _ = await source.scores(tmdbID: 603, mediaType: .movie)

        let written = String(decoding: try #require(storage.load()), as: UTF8.self)
        #expect(written.contains("tt0133093"))
        #expect(!written.contains(testOMDbKey))
        #expect(!written.contains("apikey"))
    }
}

@MainActor
@Suite("Score board")
struct ScoreBoardTests {
    private let source = FakeTitleScoreSource(["movie/603": SampleScores.matrix])

    @Test("Nothing is known before focus rests on a title")
    func startsEmpty() {
        #expect(ScoreBoard(source: source).scores(for: "movie/603") == nil)
    }

    @Test("Loading makes a title's scores known")
    func loads() async {
        let board = ScoreBoard(source: source, pause: .zero)
        await board.load(tmdbID: 603, mediaType: .movie)
        #expect(board.scores(for: "movie/603") == SampleScores.matrix)
        #expect(board.scores(for: "tv/603") == nil)
    }

    @Test("Known scores are not fetched again")
    func knownIsKept() async {
        let board = ScoreBoard(source: source, pause: .zero)
        await board.load(tmdbID: 603, mediaType: .movie)
        await board.load(tmdbID: 603, mediaType: .movie)
        #expect(await source.requests.count == 1)
    }

    @Test("A title with no scores is remembered as such")
    func emptyIsKnown() async {
        let board = ScoreBoard(source: source, pause: .zero)
        await board.load(tmdbID: 1, mediaType: .movie)
        await board.load(tmdbID: 1, mediaType: .movie)
        #expect(board.scores(for: "movie/1") == Scores.none)
        #expect(await source.requests.count == 1)
    }

    @Test("Moving on before the pause ends costs no request")
    func movingOnCancels() async {
        let board = ScoreBoard(source: source, pause: .seconds(60))
        let task = Task { await board.load(tmdbID: 603, mediaType: .movie) }
        await Task.yield()
        task.cancel()
        await task.value

        #expect(await source.requests.isEmpty)
        #expect(board.scores(for: "movie/603") == nil)
    }

    @Test("A failed fetch records nothing, so the next visit tries again")
    func failureIsRetried() async {
        await source.fail()
        let board = ScoreBoard(source: source, pause: .zero)
        await board.load(tmdbID: 603, mediaType: .movie)
        #expect(board.scores(for: "movie/603") == nil)

        await source.stopFailing()
        await board.load(tmdbID: 603, mediaType: .movie)
        #expect(board.scores(for: "movie/603") == SampleScores.matrix)
    }

    @Test("The default board has no source and knows nothing")
    func defaultBoard() async {
        let board = ScoreBoard(pause: .zero)
        await board.load(tmdbID: 603, mediaType: .movie)
        #expect(board.scores(for: "movie/603") == nil)
    }
}
