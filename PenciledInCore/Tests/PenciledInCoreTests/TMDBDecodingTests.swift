import Foundation
import Testing

@testable import PenciledInCore

/// The catalog reading real, saved TMDB responses.
@Suite("TMDB responses")
struct TMDBDecodingTests {
    @Test("Search returns movies and TV shows and leaves out people")
    func search() async throws {
        let (catalog, _) = makeCatalog(body: try Fixture.tmdb("search-multi"))

        let results = try await catalog.search("matrix")

        // The saved page has 20 results, one of them a person.
        #expect(results.count == 19)
        let first = try #require(results.first)
        #expect(first.tmdbID == 603)
        #expect(first.mediaType == .movie)
        #expect(first.title == "The Matrix")
        #expect(first.posterPath == "/dXNAPwY7VrqMAo51EKhhCJfaGb5.jpg")
        #expect(first.backdropPath == "/bFrAd2tAgmuS81EOSrNobqZ0eks.jpg")
        #expect(first.releaseYear == 1999)
        #expect(first.overview?.hasPrefix("The Matrix tells the story of a computer") == true)
        #expect(first.id == "movie/603")

        let show = try #require(results.first { $0.mediaType == .tv })
        #expect(show.tmdbID == 711)
        #expect(show.title == "Threat Matrix")
        #expect(show.releaseYear == 2003)
        #expect(show.id == "tv/711")
    }

    @Test("A search with no matches returns an empty list")
    func searchWithNoResults() async throws {
        let (catalog, _) = makeCatalog(body: try Fixture.tmdb("search-no-results"))

        #expect(try await catalog.search("zzzz").isEmpty)
    }

    @Test("Trending returns movies and TV shows in the service's order")
    func trending() async throws {
        let (catalog, _) = makeCatalog(body: try Fixture.tmdb("trending-all-week"))

        let results = try await catalog.trendingThisWeek()

        #expect(results.count == 20)
        #expect(results.first?.tmdbID == 1_003_596)
        #expect(results.first?.title == "Avengers: Doomsday")
        #expect(results.first?.mediaType == .movie)
        let show = try #require(results.first { $0.mediaType == .tv })
        #expect(show.tmdbID == 296_244)
        #expect(show.title == "Frisco King")
        #expect(Set(results.map(\.id)).count == results.count)
    }

    @Test("Popular on streaming mixes the movie and TV lists, taking each in turn")
    func popularOnStreaming() async throws {
        let transport = FakeHTTPTransport(
            .response(status: 404, body: Data()),
            byPath: [
                "/3/discover/movie": .response(
                    status: 200, body: try Fixture.tmdb("discover-movie")),
                "/3/discover/tv": .response(status: 200, body: try Fixture.tmdb("discover-tv")),
            ])
        let catalog = TMDBTitleCatalog(readToken: testToken, transport: transport)

        let results = try await catalog.popularOnStreaming(providerIDs: [])

        // Twenty of each, which the service does not label with a type.
        #expect(results.count == 40)
        #expect(results[0].id == "movie/1457866")
        #expect(results[0].title == "THE FURTHER MIS-ADVENTURES OF CLIFF BOOTH")
        #expect(results[1].id == "tv/224377")
        #expect(results[1].title == "Harry Potter")
        #expect(results[1].releaseYear == 2026)
        #expect(results[2].mediaType == .movie)
        #expect(results[3].mediaType == .tv)
        #expect(results.count { $0.mediaType == .movie } == 20)
        #expect(Set(results.map(\.id)).count == results.count)
    }

    @Test("Popular on streaming fails when either of its two lists fails")
    func popularOnStreamingHalfFails() async throws {
        let transport = FakeHTTPTransport(
            .response(status: 500, body: Data()),
            byPath: [
                "/3/discover/movie": .response(
                    status: 200, body: try Fixture.tmdb("discover-movie"))
            ])
        let catalog = TMDBTitleCatalog(readToken: testToken, transport: transport)

        await #expect(throws: TitleCatalogError.unavailable) {
            _ = try await catalog.popularOnStreaming(providerIDs: [])
        }
    }

    @Test("The best of a genre and decade returns titles of the kind asked for, in order")
    func topRated() async throws {
        let (movies, _) = makeCatalog(body: try Fixture.tmdb("discover-movie-1980s-scifi"))
        let films = try await movies.topRated(
            .movie, genre: .sciFiFantasy, in: .eighties, providerIDs: [])
        #expect(films.count == 20)
        #expect(films.first?.id == "movie/1891")
        #expect(films.first?.title == "The Empire Strikes Back")
        #expect(films[1].title == "Aliens")
        #expect(films.allSatisfy { $0.mediaType == .movie })
        #expect(films.allSatisfy { $0.releaseYear.map(Decade.eighties.contains(year:)) == true })

        let (shows, _) = makeCatalog(body: try Fixture.tmdb("discover-tv-1980s-comedy"))
        let series = try await shows.topRated(.tv, genre: .comedy, in: .eighties, providerIDs: [])
        #expect(series.count == 20)
        #expect(series.first?.id == "tv/4500")
        #expect(series.first?.title == "The Wonder Years")
        #expect(series.allSatisfy { $0.mediaType == .tv })
        #expect(series.allSatisfy { $0.releaseYear.map(Decade.eighties.contains(year:)) == true })
    }

    @Test("Mixing two lists keeps each one's order and stops at the list limit")
    func interleaving() {
        func titles(_ mediaType: MediaType, _ count: Int) -> [TitleSummary] {
            (1...count).map { TitleSummary(tmdbID: $0, mediaType: mediaType, title: "T\($0)") }
        }
        let mixed = TMDBTitleCatalog.interleaved(titles(.movie, 1), titles(.tv, 3))
        #expect(mixed.map(\.id) == ["movie/1", "tv/1", "tv/2", "tv/3"])
        #expect(TMDBTitleCatalog.interleaved([], []).isEmpty)
        #expect(TMDBTitleCatalog.interleaved(titles(.movie, 30), titles(.tv, 30)).count == 40)
    }

    @Test("Now playing returns movies, which the service does not label with a type")
    func nowPlaying() async throws {
        let (catalog, _) = makeCatalog(body: try Fixture.tmdb("movie-now-playing"))

        let results = try await catalog.nowPlaying()

        #expect(results.count == 20)
        #expect(results.allSatisfy { $0.mediaType == .movie })
        #expect(results.first?.title == "Avengers: Doomsday")
        #expect(results.first?.posterPath == "/jzPwsojjFStf5lR5Nm07w2hH56G.jpg")
        #expect(results.first?.releaseYear == 2026)
    }

    @Test("Upcoming returns movies")
    func upcoming() async throws {
        let (catalog, _) = makeCatalog(body: try Fixture.tmdb("movie-upcoming"))

        let results = try await catalog.upcoming()

        #expect(results.count == 20)
        #expect(results.allSatisfy { $0.mediaType == .movie })
        #expect(results.first?.tmdbID == 1_260_649)
        #expect(results.first?.title == "Jumanji: Open World")
    }

    @Test("Movie detail carries everything the Detail screen shows")
    func movieDetail() async throws {
        let (catalog, _) = makeCatalog(body: try Fixture.tmdb("movie-detail"))

        let detail = try await catalog.detail(tmdbID: 603, mediaType: .movie)

        #expect(detail.summary.tmdbID == 603)
        #expect(detail.summary.mediaType == .movie)
        #expect(detail.summary.title == "The Matrix")
        #expect(detail.summary.releaseYear == 1999)
        #expect(detail.summary.posterPath == "/dXNAPwY7VrqMAo51EKhhCJfaGb5.jpg")
        #expect(detail.summary.backdropPath == "/bFrAd2tAgmuS81EOSrNobqZ0eks.jpg")
        #expect(detail.summary.overview?.hasPrefix("The Matrix tells the story") == true)
        #expect(detail.genres == ["Action", "Science Fiction"])
        #expect(detail.runtimeMinutes == 136)
        #expect(detail.numberOfSeasons == nil)
        #expect(detail.imdbID == "tt0133093")

        // The best-rated logo is an SVG, which cannot be drawn. The first PNG wins.
        #expect(detail.logoPath == "/iWxxHjuJ1vCLQcg3iiOMucvbrF1.png")

        // The cast is cut to the limit, in billing order.
        #expect(detail.cast.count == 20)
        #expect(
            detail.cast.prefix(3).map(\.name) == [
                "Keanu Reeves", "Laurence Fishburne", "Carrie-Anne Moss",
            ])
        #expect(detail.cast.first?.id == 6384)
        #expect(detail.cast.first?.character == "Neo")
        #expect(detail.cast.first?.profilePath == "/8RZLOyYGsoRe9p44q3xin9QkMHv.jpg")

        // The first official YouTube trailer, not a featurette or clip.
        #expect(detail.trailer?.youTubeKey == "FVI84Dfx2-I")
        #expect(detail.trailer?.name == "Official 25th Anniversary Trailer #3")

        // United States availability, grouped, in the service's display order.
        #expect(detail.availability.subscription.map(\.name) == ["YouTube TV"])
        #expect(detail.availability.subscription.first?.id == 2528)
        #expect(detail.availability.free.map(\.name) == ["Pluto TV"])
        #expect(
            detail.availability.rent.map(\.id) == [10, 2, 3, 192, 7, 486, 538])
        #expect(
            detail.availability.buy.map(\.name) == [
                "Amazon Video", "Apple TV Store", "Google Play Movies", "YouTube",
                "Fandango At Home",
            ])
        #expect(detail.availability.free.first?.logoPath == "/fN4czqaMQNLeF6sSSIjGbAWzvwK.png")
        #expect(!detail.availability.isEmpty)
    }

    @Test("TV detail reads the show's name, seasons, and IMDb identifier")
    func tvDetail() async throws {
        let (catalog, _) = makeCatalog(body: try Fixture.tmdb("tv-detail"))

        let detail = try await catalog.detail(tmdbID: 1396, mediaType: .tv)

        #expect(detail.summary.tmdbID == 1396)
        #expect(detail.summary.mediaType == .tv)
        #expect(detail.summary.title == "Breaking Bad")
        #expect(detail.summary.releaseYear == 2008)
        #expect(detail.summary.posterPath == "/anFx9aTOOYqgS3v7x3R84Kz67ly.jpg")
        #expect(detail.genres == ["Drama", "Crime"])
        #expect(detail.numberOfSeasons == 5)
        // The service lists no episode running time for this show.
        #expect(detail.runtimeMinutes == nil)
        // A TV show's IMDb identifier is only in the external identifiers.
        #expect(detail.imdbID == "tt0903747")
        #expect(detail.logoPath == "/chw44B2VnLha8iiTdyZcIW0ZELC.png")
        #expect(detail.cast.count == 8)
        #expect(detail.cast.prefix(2).map(\.name) == ["Bryan Cranston", "Aaron Paul"])
        // The only trailer is unofficial; it is still used.
        #expect(detail.trailer?.youTubeKey == "VFkjBy2b50Q")
        #expect(detail.availability.subscription.map(\.id) == [8, 1796])
        #expect(detail.availability.subscription.first?.name == "Netflix")
        #expect(detail.availability.buy.map(\.id) == [10, 2, 3, 7])
        #expect(detail.availability.free.isEmpty)
        #expect(detail.availability.rent.isEmpty)
    }

    @Test("Movie availability on its own matches the availability inside detail")
    func movieAvailability() async throws {
        let (catalog, _) = makeCatalog(body: try Fixture.tmdb("movie-watch-providers"))
        let (detailCatalog, _) = makeCatalog(body: try Fixture.tmdb("movie-detail"))

        let availability = try await catalog.availability(tmdbID: 603, mediaType: .movie)

        #expect(availability.subscription.map(\.name) == ["YouTube TV"])
        #expect(availability.free.map(\.name) == ["Pluto TV"])
        #expect(availability.rent.map(\.id) == [10, 2, 3, 192, 7, 486, 538])
        #expect(availability.buy.count == 5)
        #expect(
            availability
                == (try await detailCatalog.detail(tmdbID: 603, mediaType: .movie)).availability)
    }

    @Test("TV availability lists the subscription services in display order")
    func tvAvailability() async throws {
        let (catalog, _) = makeCatalog(body: try Fixture.tmdb("tv-watch-providers"))

        let availability = try await catalog.availability(tmdbID: 1396, mediaType: .tv)

        #expect(availability.subscription.map(\.id) == [8, 1796])
        #expect(availability.subscription.first?.name == "Netflix")
        #expect(availability.buy.map(\.id) == [10, 2, 3, 7])
        #expect(availability.free.isEmpty)
    }

    @Test("A title available nowhere in the United States has no availability")
    func availabilityOutsideTheUnitedStates() async throws {
        let body = try json([
            "id": 603,
            "results": ["GB": ["flatrate": [["provider_id": 8, "provider_name": "Netflix"]]]],
        ])
        let (catalog, _) = makeCatalog(body: body)

        #expect(try await catalog.availability(tmdbID: 603, mediaType: .movie).isEmpty)
    }

    @Test("A title that does not exist is reported as not found")
    func notFound() async throws {
        let (catalog, _) = makeCatalog(status: 404, body: try Fixture.tmdb("not-found"))

        await #expect(throws: TitleCatalogError.notFound) {
            try await catalog.detail(tmdbID: 999_999_999, mediaType: .movie)
        }
    }

    @Test("A detail with only an identifier and a title is still usable")
    func minimalDetail() async throws {
        let (catalog, _) = makeCatalog(body: try json(["id": 603, "title": "The Matrix"]))

        let detail = try await catalog.detail(tmdbID: 603, mediaType: .movie)

        #expect(detail.summary.title == "The Matrix")
        #expect(detail.summary.overview == nil)
        #expect(detail.summary.posterPath == nil)
        #expect(detail.summary.releaseYear == nil)
        #expect(detail.genres.isEmpty)
        #expect(detail.runtimeMinutes == nil)
        #expect(detail.imdbID == nil)
        #expect(detail.logoPath == nil)
        #expect(detail.cast.isEmpty)
        #expect(detail.trailer == nil)
        #expect(detail.availability.isEmpty)
        #expect(detail.availability == .none)
    }

    @Test("A title with no United States availability has none")
    func noUnitedStatesAvailability() async throws {
        let body = try json([
            "id": 603, "title": "The Matrix",
            "watch/providers": [
                "results": ["GB": ["flatrate": [["provider_id": 8, "provider_name": "Netflix"]]]]
            ],
        ])
        let (catalog, _) = makeCatalog(body: body)

        #expect(try await catalog.detail(tmdbID: 603, mediaType: .movie).availability.isEmpty)
    }

    // MARK: IMDb identifiers

    @Test("A movie's IMDb identifier")
    func movieIMDbID() async throws {
        let (catalog, transport) = makeCatalog(body: try Fixture.tmdb("movie-external-ids"))
        #expect(try await catalog.imdbID(tmdbID: 603, mediaType: .movie) == "tt0133093")

        let request = try #require(await transport.requests.first)
        #expect(request.url?.path() == "/3/movie/603/external_ids")
        #expect(request.url?.query() == nil)
    }

    @Test("A TV show's IMDb identifier")
    func tvIMDbID() async throws {
        let (catalog, transport) = makeCatalog(body: try Fixture.tmdb("tv-external-ids"))
        #expect(try await catalog.imdbID(tmdbID: 1396, mediaType: .tv) == "tt0903747")
        #expect(await transport.requests.first?.url?.path() == "/3/tv/1396/external_ids")
    }

    @Test(
        "A missing or unusable IMDb identifier is no identifier",
        arguments: [
            #"{"id": 603, "imdb_id": null}"#, #"{"id": 603}"#, #"{"id": 603, "imdb_id": ""}"#,
            #"{"id": 603, "imdb_id": 133093}"#, #"{"id": 603, "imdb_id": "tt0133093&apikey=x"}"#,
            #"{"id": 603, "imdb_id": "https://example.com/tt0133093"}"#,
        ])
    func noIMDbID(body: String) async throws {
        let (catalog, _) = makeCatalog(body: Data(body.utf8))
        #expect(try await catalog.imdbID(tmdbID: 603, mediaType: .movie) == nil)
    }

    @Test("An answer about a different title is rejected")
    func imdbIDForAnotherTitle() async throws {
        let (catalog, _) = makeCatalog(body: try Fixture.tmdb("tv-external-ids"))
        await #expect(throws: TitleCatalogError.malformedResponse) {
            try await catalog.imdbID(tmdbID: 603, mediaType: .movie)
        }
    }

    @Test("An impossible title number is not sent")
    func imdbIDInvalidNumber() async throws {
        let (catalog, transport) = makeCatalog(body: try Fixture.tmdb("movie-external-ids"))
        await #expect(throws: TitleCatalogError.notFound) {
            try await catalog.imdbID(tmdbID: 0, mediaType: .movie)
        }
        #expect(await transport.requests.isEmpty)
    }
}
