import Foundation
import Testing

@testable import PenciledInCore

/// Security tests. Web service responses are untrusted: whatever arrives, the
/// catalog must not crash, must not pass on anything unbounded or unchecked,
/// and must report a plain error.
@Suite("TMDB malformed responses")
struct TMDBMalformedResponseTests {
    struct Body: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let data: Data

        init(_ description: String, _ data: Data) {
            self.testDescription = description
            self.data = data
        }

        init(_ description: String, _ text: String) {
            self.init(description, Data(text.utf8))
        }
    }

    /// Bodies that are wrong for every call.
    static let unusableBodies: [Body] = [
        Body("empty body", Data()),
        Body("whitespace only", "   \n"),
        Body("null", "null"),
        Body("an array", "[]"),
        Body("a string", #""results""#),
        Body("a number", "42"),
        Body("an empty object", "{}"),
        Body("truncated JSON", #"{"id":603,"title":"The Matrix","results":[{"id":1,"#),
        Body("an HTML error page", "<html><body><h1>502 Bad Gateway</h1></body></html>"),
        Body("invalid UTF-8 bytes", Data([0xFF, 0xFE, 0xFD, 0x00, 0xC3, 0x28])),
        Body(
            "invalid UTF-8 inside a string",
            Data(#"{"id":603,"title":"A","name":"A","results":[],"unread_field":""#.utf8)
                + Data([0xC3, 0x28, 0xFF]) + Data(#""}"#.utf8)),
        Body("results of the wrong type and no identifier", #"{"results":"none"}"#),
        Body("results as an object", #"{"id":"603","results":{"0":{"id":1}}}"#),
        Body("identifier as a string", #"{"id":"603","title":"A","name":"A","results":7}"#),
        Body("identifier as a fraction", #"{"id":603.5,"title":"A","name":"A","results":null}"#),
        Body(
            "a body over the size limit",
            Data(#"{"id":603,"title":"A","name":"A","results":[]}"#.utf8)
                + Data(repeating: 0x20, count: 2_000_001)),
        Body("deeply nested arrays", String(repeating: "[", count: 100_000)),
    ]

    @Test("An unusable body is rejected by every call", arguments: unusableBodies)
    func unusableBody(body: Body) async {
        for call in CatalogCall.allCases {
            let (catalog, _) = makeCatalog(body: body.data)

            await #expect(throws: TitleCatalogError.malformedResponse, "\(call)") {
                try await call.perform(on: catalog)
            }
        }
    }

    // MARK: Lists

    @Test("Bad entries in a list are dropped and the good ones are kept, in order")
    func listDropsBadEntries() async throws {
        let body = try json([
            "results": [
                ["id": 1, "media_type": "movie", "title": "Good Movie"],
                ["id": "2", "media_type": "movie", "title": "Identifier is a string"],
                ["id": 3, "media_type": "movie"],
                ["id": 4, "media_type": "movie", "title": 99],
                ["id": 5, "media_type": "movie", "title": "   "],
                ["id": 6, "media_type": "person", "name": "A Person"],
                ["id": 7, "media_type": "collection", "title": "Unknown type"],
                ["id": 8, "media_type": 12, "title": "Type is a number"],
                ["id": 0, "media_type": "movie", "title": "Zero"],
                ["id": -9, "media_type": "movie", "title": "Negative"],
                ["id": 10, "media_type": "tv", "title": "Show with a movie's field"],
                ["id": 11, "title": "No type in a list that needs one"],
                NSNull(), 17, "text", [1, 2, 3], [:] as [String: Any],
                ["id": 12, "media_type": "tv", "name": "Good Show", "poster_path": 5],
                ["id": 13, "media_type": "tv", "name": "Good Show"],
                ["id": 1, "media_type": "movie", "title": "Repeat of the first"],
            ]
        ])
        let (catalog, _) = makeCatalog(body: body)

        let results = try await catalog.trendingThisWeek()

        #expect(results.map(\.id) == ["movie/1", "tv/13"])
        #expect(results.map(\.title) == ["Good Movie", "Good Show"])
    }

    @Test("A list of nothing but bad entries is an empty list, not an error")
    func listOfOnlyBadEntries() async throws {
        let (catalog, _) = makeCatalog(body: Data(#"{"results":[null,1,"x",{},[]]}"#.utf8))

        #expect(try await catalog.search("matrix").isEmpty)
    }

    @Test("An oversized list is cut to the limit", arguments: [41, 1_000, 20_000])
    func oversizedList(count: Int) async throws {
        let items = (1...count).map { ["id": $0, "media_type": "movie", "title": "Movie \($0)"] }
        let (catalog, _) = makeCatalog(body: try json(["results": items]))

        let results = try await catalog.search("matrix")

        #expect(results.count == 40)
        #expect(results.first?.tmdbID == 1)
        #expect(results.last?.tmdbID == 40)
    }

    @Test("Oversized text is cut to its limit")
    func oversizedText() async throws {
        let item: [String: Any] = [
            "id": 1, "media_type": "movie",
            "title": String(repeating: "T", count: 50_000),
            "overview": String(repeating: "O", count: 500_000),
        ]
        let (catalog, _) = makeCatalog(body: try json(["results": [item]]))

        let result = try #require(try await catalog.search("matrix").first)

        #expect(result.title.count == 300)
        #expect(result.overview?.count == 2_000)
    }

    @Test("Control characters are removed from text")
    func controlCharactersAreRemoved() async throws {
        let item: [String: Any] = [
            "id": 1, "media_type": "movie",
            "title": "\u{0000}The\u{001B}[31m Matrix\u{0007}\n",
            "overview": "Line one\nLine two\ttabbed\u{0000}",
        ]
        let (catalog, _) = makeCatalog(body: try json(["results": [item]]))

        let result = try #require(try await catalog.search("matrix").first)

        #expect(result.title == "The[31m Matrix")
        #expect(result.overview == "Line one Line two tabbed")
    }

    @Test(
        "An image path that is not a plain TMDB path is discarded",
        arguments: [
            "https://evil.example/poster.jpg",
            "//evil.example/poster.jpg",
            "/../../../etc/passwd",
            "/a/b.jpg",
            "/poster.jpg?size=huge",
            "/poster.svg",
            "/poster.gif",
            "poster.jpg",
            "/poster",
            "/%2e%2e/poster.jpg",
            "javascript:alert(1)",
            "",
        ])
    func hostileImagePath(path: String) async throws {
        let item: [String: Any] = [
            "id": 1, "media_type": "movie", "title": "The Matrix",
            "poster_path": path, "backdrop_path": path,
        ]
        let (catalog, _) = makeCatalog(body: try json(["results": [item]]))

        let result = try #require(try await catalog.search("matrix").first)

        #expect(result.posterPath == nil)
        #expect(result.backdropPath == nil)
        #expect(TMDBImage.url(path: path, size: .poster) == nil)
    }

    @Test(
        "A date that is not a date gives no year",
        arguments: ["", "1999", "99-03-31", "soon", "1999-03-31T00:00:00Z"])
    func badDate(date: String) async throws {
        let item: [String: Any] = [
            "id": 1, "media_type": "movie", "title": "The Matrix", "release_date": date,
        ]
        let (catalog, _) = makeCatalog(body: try json(["results": [item]]))

        #expect(try await catalog.search("matrix").first?.releaseYear == nil)
    }

    // MARK: Detail

    @Test("A detail for a different title than the one requested is rejected")
    func detailForWrongTitle() async throws {
        let (catalog, _) = makeCatalog(body: try json(["id": 604, "title": "The Matrix Reloaded"]))

        await #expect(throws: TitleCatalogError.malformedResponse) {
            try await catalog.detail(tmdbID: 603, mediaType: .movie)
        }
    }

    @Test(
        "A detail with a field of the wrong type is rejected",
        arguments: [
            #"{"id":603}"#,
            #"{"id":603,"title":42}"#,
            #"{"id":603,"title":""}"#,
            #"{"id":603,"title":"The Matrix","runtime":"long"}"#,
            #"{"id":603,"title":"The Matrix","overview":["a"]}"#,
            #"{"id":603,"title":"The Matrix","genres":"Action"}"#,
            #"{"id":603,"title":"The Matrix","credits":[]}"#,
            #"{"id":603,"title":"The Matrix","credits":{"cast":"everyone"}}"#,
            #"{"id":603,"title":"The Matrix","videos":{"results":{}}}"#,
            #"{"id":603,"title":"The Matrix","watch/providers":"none"}"#,
            #"{"id":603,"title":"The Matrix","watch/providers":{"results":{"US":[]}}}"#,
            #"{"id":603,"title":"The Matrix","images":{"logos":1}}"#,
            #"{"id":603,"title":"The Matrix","external_ids":"tt0133093"}"#,
        ])
    func detailWithWrongTypes(body: String) async {
        let (catalog, _) = makeCatalog(body: Data(body.utf8))

        await #expect(throws: TitleCatalogError.malformedResponse) {
            try await catalog.detail(tmdbID: 603, mediaType: .movie)
        }
    }

    @Test(
        "A malformed availability response is rejected",
        arguments: [
            #"{"id":603}"#,
            #"{"id":604,"results":{}}"#,
            #"{"id":603,"results":[]}"#,
            #"{"id":603,"results":{"US":"everywhere"}}"#,
            #"{"id":603,"results":{"US":{"flatrate":"Netflix"}}}"#,
        ])
    func malformedAvailability(body: String) async {
        let (catalog, _) = makeCatalog(body: Data(body.utf8))

        await #expect(throws: TitleCatalogError.malformedResponse) {
            try await catalog.availability(tmdbID: 603, mediaType: .movie)
        }
    }

    @Test("Oversized and bad provider entries in an availability response are handled")
    func availabilityIsBoundedAndFiltered() async throws {
        let providers: [Any] =
            [["provider_id": "x", "provider_name": "Bad"], NSNull(), 4]
            + (1...2_000).map {
                ["provider_id": $0, "provider_name": "Service \($0)", "display_priority": $0]
            }
        let body = try json([
            "id": 603, "results": ["US": ["flatrate": providers, "ads": providers]],
        ])
        let (catalog, _) = makeCatalog(body: body)

        let availability = try await catalog.availability(tmdbID: 603, mediaType: .movie)

        #expect(availability.subscription.count == 20)
        #expect(availability.subscription.first?.name == "Service 1")
        #expect(availability.free.count == 20)
    }

    @Test("A TV detail that carries only a movie's title field is rejected")
    func tvDetailNeedsAName() async throws {
        let (catalog, _) = makeCatalog(body: try json(["id": 1396, "title": "Breaking Bad"]))

        await #expect(throws: TitleCatalogError.malformedResponse) {
            try await catalog.detail(tmdbID: 1396, mediaType: .tv)
        }
    }

    @Test("Oversized lists inside a detail are cut to their limits")
    func oversizedDetailLists() async throws {
        let cast = (1...2_000).map { ["id": $0, "name": "Actor \($0)", "character": "Role"] }
        let providers = (1...2_000).map {
            ["provider_id": $0, "provider_name": "Service \($0)", "display_priority": $0]
        }
        let genres = (1...2_000).map { ["id": $0, "name": "Genre \($0)"] }
        let body = try json([
            "id": 603, "title": "The Matrix",
            "genres": genres,
            "credits": ["cast": cast],
            "watch/providers": [
                "results": [
                    "US": [
                        "flatrate": providers, "free": providers, "ads": providers,
                        "rent": providers, "buy": providers,
                    ]
                ]
            ],
        ])
        let (catalog, _) = makeCatalog(body: body)

        let detail = try await catalog.detail(tmdbID: 603, mediaType: .movie)

        #expect(detail.genres.count == 8)
        #expect(detail.cast.count == 20)
        #expect(detail.availability.subscription.count == 20)
        #expect(detail.availability.free.count == 20)
        #expect(detail.availability.rent.count == 20)
        #expect(detail.availability.buy.count == 20)
    }

    @Test("Bad entries inside a detail are dropped and the rest is kept")
    func detailDropsBadEntries() async throws {
        let body = try json([
            "id": 603, "title": "The Matrix",
            "imdb_id": "tt0133093'; DROP TABLE",
            "external_ids": ["imdb_id": "https://evil.example"],
            "runtime": -5,
            "genres": [["name": "Action"], ["name": 4], NSNull(), ["id": 1], ["name": "  "]],
            "credits": [
                "cast": [
                    ["id": 1, "name": "Good Actor", "profile_path": "https://evil.example/a.jpg"],
                    ["id": 1, "name": "Same person, second role"],
                    ["id": "2", "name": "Identifier is a string"],
                    ["id": 0, "name": "Zero"],
                    ["id": 3], "text", NSNull(),
                    ["id": 4, "name": "Another Good Actor", "character": 7],
                    ["id": 5, "name": "Third Good Actor", "character": "Hero"],
                ]
            ],
            "videos": [
                "results": [
                    ["name": "Vimeo", "key": "abcdefghijk", "site": "Vimeo", "type": "Trailer"],
                    ["name": "Clip", "key": "abcdefghijk", "site": "YouTube", "type": "Clip"],
                    [
                        "name": "Bad key", "key": "../../watch?v=x", "site": "YouTube",
                        "type": "Trailer", "official": true,
                    ],
                    [
                        "name": "URL as key", "key": "https://evil.example", "site": "YouTube",
                        "type": "Trailer",
                    ],
                    ["name": 5, "key": "abcdefghijk", "site": "YouTube", "type": "Trailer"],
                    [
                        "name": "Good Trailer", "key": "abcdefghijk", "site": "YouTube",
                        "type": "Trailer",
                    ],
                ]
            ],
            "images": [
                "logos": [
                    ["file_path": "https://evil.example/logo.png", "iso_639_1": "en"],
                    ["file_path": "/french.png", "iso_639_1": "fr"],
                    ["file_path": "/neutral.png", "iso_639_1": NSNull()],
                    ["iso_639_1": "en"],
                ]
            ],
            "watch/providers": [
                "results": [
                    "US": [
                        "link": "https://evil.example/watch",
                        "flatrate": [
                            ["provider_id": 8, "provider_name": "Netflix", "display_priority": 2],
                            ["provider_id": 8, "provider_name": "Netflix again"],
                            ["provider_id": "9", "provider_name": "Identifier is a string"],
                            ["provider_id": -1, "provider_name": "Negative"],
                            ["provider_id": 10], NSNull(), 3,
                            [
                                "provider_id": 15, "provider_name": "Hulu", "display_priority": 1,
                                "logo_path": "/../hulu.png",
                            ],
                        ],
                    ]
                ]
            ],
        ])
        let (catalog, _) = makeCatalog(body: body)

        let detail = try await catalog.detail(tmdbID: 603, mediaType: .movie)

        #expect(detail.imdbID == nil)
        #expect(detail.runtimeMinutes == nil)
        #expect(detail.genres == ["Action"])
        #expect(detail.cast.map(\.name) == ["Good Actor", "Third Good Actor"])
        #expect(detail.cast.first?.profilePath == nil)
        #expect(detail.trailer == Trailer(name: "Good Trailer", youTubeKey: "abcdefghijk"))
        // The English logo is unusable and the French one is not wanted.
        #expect(detail.logoPath == "/neutral.png")
        #expect(detail.availability.subscription.map(\.name) == ["Hulu", "Netflix"])
        #expect(detail.availability.subscription.first?.logoPath == nil)
    }

    @Test("Seasons and runtime outside a sane range are discarded")
    func insaneNumbers() async throws {
        let body = try json([
            "id": 1396, "name": "Breaking Bad",
            "number_of_seasons": 1_000_000, "episode_run_time": [999_999, 47],
        ])
        let (catalog, _) = makeCatalog(body: body)

        let detail = try await catalog.detail(tmdbID: 1396, mediaType: .tv)

        #expect(detail.numberOfSeasons == nil)
        #expect(detail.runtimeMinutes == nil)
    }
}
