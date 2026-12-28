import Foundation
import Testing

@testable import PenciledInCore

@Suite("TMDB requests")
struct TMDBRequestTests {
    private let emptyList = Data(#"{"page":1,"results":[]}"#.utf8)

    // MARK: What is sent

    @Test("Search asks the multi search endpoint for movies and TV shows")
    func searchRequest() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        _ = try await catalog.search("  matrix ")

        let request = try #require(await transport.requests.first)
        #expect(await transport.requests.count == 1)
        #expect(request.httpMethod == "GET")
        #expect(request.url?.scheme == "https")
        #expect(request.url?.host == "api.themoviedb.org")
        #expect(request.url?.path == "/3/search/multi")
        #expect(
            try queryItems(of: request) == [
                "query": "matrix", "include_adult": "false", "language": "en-US", "page": "1",
            ])
    }

    @Test("Trending asks for all media this week")
    func trendingRequest() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        _ = try await catalog.trendingThisWeek()

        let request = try #require(await transport.requests.first)
        #expect(request.url?.path == "/3/trending/all/week")
        #expect(try queryItems(of: request) == ["language": "en-US"])
    }

    @Test("Popular on streaming asks for movies and TV shows a US subscription includes")
    func popularOnStreamingRequest() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        _ = try await catalog.popularOnStreaming(providerIDs: [])

        let requests = await transport.requests.sorted {
            ($0.url?.path ?? "") < ($1.url?.path ?? "")
        }
        #expect(requests.map(\.url?.path) == ["/3/discover/movie", "/3/discover/tv"])
        let shared = [
            "language": "en-US", "page": "1", "sort_by": "popularity.desc",
            "include_adult": "false", "watch_region": "US",
            "with_watch_monetization_types": "flatrate",
            // Titles only a few people have rated are left out.
            "vote_count.gte": "300",
        ]
        #expect(try queryItems(of: requests[0]) == shared)
        // Daily news, soap and talk shows are left out of the TV list.
        #expect(
            try queryItems(of: requests[1])
                == shared.merging(["without_genres": "10763,10766,10767"]) { $1 })
    }

    @Test("Popular on streaming names the services to look on, any one of them")
    func popularOnStreamingProviders() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        // Numbers that cannot be providers are left out.
        _ = try await catalog.popularOnStreaming(providerIDs: [1796, 8, 175, 0, -4])

        let requests = await transport.requests
        #expect(requests.count == 2)
        for request in requests {
            #expect(try queryItems(of: request)["with_watch_providers"] == "8|175|1796")
            // The separator is escaped, not sent raw.
            #expect(request.url?.absoluteString.contains("8%7C175%7C1796") == true)
        }
    }

    @Test("Popular on streaming names only so many services")
    func popularOnStreamingProviderLimit() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        _ = try await catalog.popularOnStreaming(providerIDs: Set(1...500))

        let request = try #require(await transport.requests.first)
        let providers = try #require(try queryItems(of: request)["with_watch_providers"])
        #expect(providers.split(separator: "|").count == TMDBTitleCatalog.maximumProviders)
    }

    @Test("The best movies of a genre and decade are asked for by first release, best rated first")
    func topRatedMoviesRequest() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        _ = try await catalog.topRated(
            .movie, genre: .sciFiFantasy, in: .eighties, providerIDs: [8, 175])

        #expect(await transport.requests.count == 1)
        let request = try #require(await transport.requests.first)
        #expect(request.url?.path == "/3/discover/movie")
        #expect(
            try queryItems(of: request) == [
                "language": "en-US", "page": "1", "sort_by": "vote_average.desc",
                "include_adult": "false", "watch_region": "US",
                "with_watch_monetization_types": "flatrate", "vote_count.gte": "300",
                "primary_release_date.gte": "1980-01-01",
                "primary_release_date.lte": "1989-12-31", "with_watch_providers": "8|175",
                // Science Fiction or Fantasy, and not animated.
                "with_genres": "878|14", "without_genres": "16",
                // Made in English.
                "with_original_language": "en",
            ])
    }

    @Test("The best TV shows of a genre and decade are asked for by first air date")
    func topRatedShowsRequest() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        _ = try await catalog.topRated(.tv, genre: .comedy, in: .twenties, providerIDs: [])

        let request = try #require(await transport.requests.first)
        #expect(request.url?.path == "/3/discover/tv")
        #expect(
            try queryItems(of: request) == [
                "language": "en-US", "page": "1", "sort_by": "vote_average.desc",
                "include_adult": "false", "watch_region": "US",
                "with_watch_monetization_types": "flatrate", "vote_count.gte": "300",
                "first_air_date.gte": "2020-01-01", "first_air_date.lte": "2029-12-31",
                // Comedy, without daily shows and without animation.
                "with_genres": "35", "without_genres": "10763,10766,10767,16",
                "with_original_language": "en",
            ])
    }

    @Test("Animation is left out of every shelf but its own")
    func animationRequests() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        _ = try await catalog.topRated(.tv, genre: .animation, in: .eighties, providerIDs: [])
        _ = try await catalog.topRated(.movie, genre: .animation, in: .eighties, providerIDs: [])
        _ = try await catalog.popularOnStreaming(providerIDs: [])

        let requests = await transport.requests
        let shows = try queryItems(of: requests[0])
        #expect(shows["with_genres"] == "16")
        #expect(shows["without_genres"] == "10763,10766,10767")
        // Animation in any language: much of the best of it is Japanese.
        #expect(shows["with_original_language"] == nil)
        let movies = try queryItems(of: requests[1])
        #expect(movies["with_genres"] == "16")
        #expect(movies["without_genres"] == nil)
        #expect(movies["with_original_language"] == nil)
        // The popular shelf is not split by genre and keeps its animation.
        for request in requests.dropFirst(2) {
            let items = try queryItems(of: request)
            #expect(items["with_genres"] == nil)
            #expect(items["without_genres"]?.contains("16") != true)
        }
    }

    @Test("Older has an end and no beginning")
    func topRatedOlderRequest() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        _ = try await catalog.topRated(.tv, genre: .drama, in: .older, providerIDs: [])

        let items = try queryItems(of: try #require(await transport.requests.first))
        #expect(items["first_air_date.lte"] == "1959-12-31")
        #expect(items["first_air_date.gte"] == nil)
        #expect(items["vote_count.gte"] == "25")
    }

    @Test("Now playing and upcoming ask for United States movie lists")
    func movieListRequests() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        _ = try await catalog.nowPlaying()
        _ = try await catalog.upcoming()

        let requests = await transport.requests
        #expect(requests.map(\.url?.path) == ["/3/movie/now_playing", "/3/movie/upcoming"])
        for request in requests {
            #expect(
                try queryItems(of: request) == ["language": "en-US", "region": "US", "page": "1"])
        }
    }

    @Test(
        "Detail asks for the title with credits, videos, availability, IDs, and images",
        arguments: [(MediaType.movie, 603, "/3/movie/603"), (MediaType.tv, 1396, "/3/tv/1396")])
    func detailRequest(mediaType: MediaType, tmdbID: Int, path: String) async throws {
        let body = try json(["id": tmdbID, "title": "A", "name": "A"])
        let (catalog, transport) = makeCatalog(body: body)

        _ = try await catalog.detail(tmdbID: tmdbID, mediaType: mediaType)

        let request = try #require(await transport.requests.first)
        #expect(request.url?.path == path)
        #expect(
            try queryItems(of: request) == [
                "append_to_response": "credits,videos,watch/providers,external_ids,images",
                "include_image_language": "en,null",
                "language": "en-US",
            ])
    }

    @Test(
        "Availability asks for the title's watch providers and nothing else",
        arguments: [
            (MediaType.movie, 603, "/3/movie/603/watch/providers"),
            (MediaType.tv, 1396, "/3/tv/1396/watch/providers"),
        ])
    func availabilityRequest(mediaType: MediaType, tmdbID: Int, path: String) async throws {
        let body = try json(["id": tmdbID, "results": [String: Any]()])
        let (catalog, transport) = makeCatalog(body: body)

        _ = try await catalog.availability(tmdbID: tmdbID, mediaType: mediaType)

        let request = try #require(await transport.requests.first)
        #expect(request.url?.path == path)
        #expect(request.url?.query == nil)
    }

    @Test("An availability request for an impossible identifier makes no request")
    func invalidAvailabilityIDMakesNoRequest() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        await #expect(throws: TitleCatalogError.notFound) {
            try await catalog.availability(tmdbID: 0, mediaType: .tv)
        }
        #expect(await transport.requests.isEmpty)
    }

    // MARK: The token

    @Test(
        "The token is sent in the Authorization header and never in the URL",
        arguments: CatalogCall.allCases)
    func tokenStaysOutOfTheURL(call: CatalogCall) async throws {
        let single: [String: Any] = [
            "id": call.tmdbID, "title": "A", "name": "A", "results": [String: Any](),
        ]
        let body = call.isList ? emptyList : try json(single)
        let (catalog, transport) = makeCatalog(body: body)

        try await call.perform(on: catalog)

        let requests = await transport.requests
        // Popular on streaming asks for movies and TV shows separately.
        #expect(requests.count == (call == .popularOnStreaming ? 2 : 1))
        for request in requests {
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer \(testToken)")
            #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
            #expect(request.url?.absoluteString.contains(testToken) == false)
            #expect(request.url?.scheme == "https")
            #expect(request.url?.host == "api.themoviedb.org")
            #expect(request.httpBody == nil)
        }
    }

    @Test("No description, interpolation, or dump of the catalog reveals the token")
    func catalogIsRedacted() {
        let (catalog, _) = makeCatalog(body: emptyList)
        var dumped = ""
        dump(catalog, to: &dumped)

        for output in ["\(catalog)", String(reflecting: catalog), dumped, "\([catalog])"] {
            #expect(!output.contains(testToken), "leaked in: \(output)")
        }
    }

    // MARK: Search input

    @Test(
        "A search query cannot change the request, whatever it contains",
        arguments: [
            "a&api_key=stolen&query=other",
            "../../account?x=1",
            "what#fragment",
            "C++ & C#",
            "50% off / 100%",
            "https://evil.example/?q=1",
            "emoji 🎬 and ünïcödé",
            "quote \" and \\ and \u{0000} null",
        ])
    func searchQueryIsOneParameter(query: String) async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        _ = try await catalog.search(query)

        let request = try #require(await transport.requests.first)
        #expect(request.url?.host == "api.themoviedb.org")
        #expect(request.url?.path == "/3/search/multi")
        #expect(request.url?.fragment == nil)
        let items = try queryItems(of: request)
        #expect(Set(items.keys) == ["query", "include_adult", "language", "page"])
        #expect(items["query"] == query)
        #expect(items["include_adult"] == "false")
    }

    @Test("A plus sign in a search is sent as a plus, not as a space")
    func searchEncodesPlus() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        _ = try await catalog.search("C++")

        let url = try #require(await transport.requests.first?.url)
        let rawQuery = try #require(
            URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedQuery)
        #expect(rawQuery.contains("query=C%2B%2B"))
        #expect(!rawQuery.contains("+"))
    }

    @Test("A very long search is cut to the limit")
    func searchQueryIsBounded() async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        _ = try await catalog.search(String(repeating: "a", count: 5_000))

        let request = try #require(await transport.requests.first)
        #expect(try queryItems(of: request)["query"]?.count == 100)
    }

    @Test("An empty search returns nothing and makes no request", arguments: ["", "   ", "\n\t "])
    func emptySearchMakesNoRequest(query: String) async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        #expect(try await catalog.search(query).isEmpty)
        #expect(await transport.requests.isEmpty)
    }

    @Test("A detail request for an impossible identifier makes no request", arguments: [0, -1])
    func invalidDetailIDMakesNoRequest(tmdbID: Int) async throws {
        let (catalog, transport) = makeCatalog(body: emptyList)

        await #expect(throws: TitleCatalogError.notFound) {
            try await catalog.detail(tmdbID: tmdbID, mediaType: .movie)
        }
        #expect(await transport.requests.isEmpty)
    }

    // MARK: Failures

    @Test(
        "An HTTP failure becomes a plain error, whatever the body says",
        arguments: [
            (401, TitleCatalogError.unauthorized),
            (403, TitleCatalogError.unauthorized),
            (404, TitleCatalogError.notFound),
            (429, TitleCatalogError.unavailable),
            (500, TitleCatalogError.unavailable),
            (503, TitleCatalogError.unavailable),
            (204, TitleCatalogError.unavailable),
            (301, TitleCatalogError.unavailable),
        ])
    func statusCodes(status: Int, expected: TitleCatalogError) async throws {
        let body = try Fixture.tmdb("not-found")

        for call in CatalogCall.allCases {
            let (catalog, _) = makeCatalog(status: status, body: body)
            await #expect(throws: expected) {
                try await call.perform(on: catalog)
            }
        }
    }

    @Test("A failed status is an error even when the body is a valid response")
    func failedStatusIgnoresBody() async throws {
        let (catalog, _) = makeCatalog(status: 500, body: try Fixture.tmdb("search-multi"))

        await #expect(throws: TitleCatalogError.unavailable) {
            try await catalog.search("matrix")
        }
    }

    @Test(
        "A network failure is reported as unavailable",
        arguments: [
            URLError.Code.timedOut, .notConnectedToInternet, .cannotFindHost,
            .secureConnectionFailed, .networkConnectionLost,
        ])
    func networkFailures(code: URLError.Code) async {
        let catalog = TMDBTitleCatalog(
            readToken: testToken, transport: FakeHTTPTransport(.urlError(code)))

        for call in CatalogCall.allCases {
            await #expect(throws: TitleCatalogError.unavailable) {
                try await call.perform(on: catalog)
            }
        }
    }

    @Test("A cancelled request is reported as cancellation, not as a failure")
    func cancellation() async {
        for reply in [FakeHTTPTransport.Reply.urlError(.cancelled), .cancellation] {
            let catalog = TMDBTitleCatalog(
                readToken: testToken, transport: FakeHTTPTransport(reply))

            await #expect(throws: CancellationError.self) {
                try await catalog.trendingThisWeek()
            }
        }
    }

    @Test("Without a key, every call reports the key as rejected", arguments: CatalogCall.allCases)
    func unconfiguredCatalog(call: CatalogCall) async {
        await #expect(throws: TitleCatalogError.unauthorized) {
            try await call.perform(on: UnconfiguredTitleCatalog())
        }
    }

    // MARK: The real transport

    @Test(
        "The real transport refuses anything that is not HTTPS, before using the network",
        arguments: [
            "http://api.themoviedb.org/3/trending/all/week", "file:///etc/hosts",
            "ftp://example.com/x",
        ])
    func transportRequiresHTTPS(urlString: String) async throws {
        let url = try #require(URL(string: urlString))

        await #expect(throws: URLError.self) {
            _ = try await URLSessionHTTPTransport().data(for: URLRequest(url: url))
        }
    }
}
