import Foundation

/// The title catalog backed by TMDB (The Movie Database).
///
/// The API Read Access Token travels only in the `Authorization` header, never
/// in a URL. This type logs nothing, and its description and mirror are
/// redacted so the token cannot reach a log by accident.
public struct TMDBTitleCatalog: TitleCatalog {
    private static let host = "api.themoviedb.org"
    private static let language = URLQueryItem(name: "language", value: "en-US")
    private static let region = URLQueryItem(name: "region", value: "US")

    private let readToken: String
    private let transport: any HTTPTransport

    public init(readToken: String, transport: any HTTPTransport = URLSessionHTTPTransport()) {
        self.readToken = readToken
        self.transport = transport
    }

    // MARK: TitleCatalog

    public func search(_ query: String) async throws -> [TitleSummary] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let response = try await get(
            "/search/multi",
            query: [
                URLQueryItem(
                    name: "query", value: String(trimmed.prefix(ResponseLimits.searchQueryLength))),
                URLQueryItem(name: "include_adult", value: "false"),
                Self.language,
                URLQueryItem(name: "page", value: "1"),
            ],
            as: TMDBListResponse.self
        )
        // Multi search also returns people. They state a media type that is
        // neither movie nor TV, so they are dropped.
        return response.summaries(defaultMediaType: nil)
    }

    public func trendingThisWeek() async throws -> [TitleSummary] {
        try await get("/trending/all/week", query: [Self.language], as: TMDBListResponse.self)
            .summaries(defaultMediaType: nil)
    }

    public func popularOnStreaming(providerIDs: Set<Int>) async throws -> [TitleSummary] {
        // TMDB lists movies and TV shows separately. Both are asked for at
        // the same time, and both must answer.
        let filters = [
            URLQueryItem(name: "vote_count.gte", value: String(Self.popularMinimumVotes))
        ]
        async let movies = discover(
            .movie, providerIDs: providerIDs, sortedBy: "popularity.desc", filters: filters)
        async let shows = discover(
            .tv, providerIDs: providerIDs, sortedBy: "popularity.desc", filters: filters)
        return Self.interleaved(try await movies, try await shows)
    }

    public func topRated(
        _ mediaType: MediaType, genre: Genre, in decade: Decade, providerIDs: Set<Int>
    ) async throws -> [TitleSummary] {
        // A movie is dated by its first release, a TV show by its first
        // episode.
        let date = mediaType == .movie ? "primary_release_date" : "first_air_date"
        var filters = [
            URLQueryItem(
                name: "vote_count.gte", value: String(decade.minimumVotes(for: mediaType))),
            URLQueryItem(name: "\(date).lte", value: "\(decade.lastYear)-12-31"),
            // "|" between numbers means any one of them.
            URLQueryItem(
                name: "with_genres",
                value: genre.tmdbGenreIDs(for: mediaType).map(String.init).joined(separator: "|")),
        ]
        if let firstYear = decade.firstYear {
            filters.append(URLQueryItem(name: "\(date).gte", value: "\(firstYear)-01-01"))
        }
        // Sorted by rating, a decade's shelves fill with titles made in
        // other languages. Only titles made in English are asked for, from
        // any country. Animation is the exception: much of the best of it is
        // Japanese.
        if genre != .animation {
            filters.append(
                URLQueryItem(name: "with_original_language", value: Self.shelfLanguage))
        }
        return try await discover(
            mediaType, providerIDs: providerIDs, sortedBy: "vote_average.desc", filters: filters,
            // Animation has its own shelf. On any other it would lead, as
            // TMDB's ratings favour it.
            excludingAnimation: genre != .animation)
    }

    public func nowPlaying() async throws -> [TitleSummary] {
        try await movieList("/movie/now_playing")
    }

    public func upcoming() async throws -> [TitleSummary] {
        try await movieList("/movie/upcoming")
    }

    public func detail(tmdbID: Int, mediaType: MediaType) async throws -> TitleDetail {
        guard tmdbID > 0 else { throw TitleCatalogError.notFound }

        let response = try await get(
            "/\(mediaType.rawValue)/\(tmdbID)",
            query: [
                URLQueryItem(
                    name: "append_to_response",
                    value: "credits,videos,watch/providers,external_ids,images"),
                // Logo art in English, plus art with no language.
                URLQueryItem(name: "include_image_language", value: "en,null"),
                Self.language,
            ],
            as: TMDBDetailResponse.self
        )
        guard let detail = response.detail(tmdbID: tmdbID, mediaType: mediaType) else {
            throw TitleCatalogError.malformedResponse
        }
        return detail
    }

    public func availability(tmdbID: Int, mediaType: MediaType) async throws -> WatchAvailability {
        guard tmdbID > 0 else { throw TitleCatalogError.notFound }

        let response = try await get(
            "/\(mediaType.rawValue)/\(tmdbID)/watch/providers",
            query: [],
            as: TMDBWatchProvidersResponse.self
        )
        guard let availability = response.availability(tmdbID: tmdbID) else {
            throw TitleCatalogError.malformedResponse
        }
        return availability
    }

    public func imdbID(tmdbID: Int, mediaType: MediaType) async throws -> String? {
        guard tmdbID > 0 else { throw TitleCatalogError.notFound }

        let response = try await get(
            "/\(mediaType.rawValue)/\(tmdbID)/external_ids",
            query: [],
            as: TMDBExternalIDsResponse.self
        )
        // An answer about another title is not an answer.
        guard response.id == tmdbID else { throw TitleCatalogError.malformedResponse }
        return ResponseSanitizer.imdbID(response.imdbID)
    }

    // MARK: Requests

    /// The fewest TMDB votes a title needs to be on the popular shelf.
    /// TMDB's popularity follows recent attention, so without a minimum the
    /// shelf is led by titles a few dozen people have rated. This also keeps
    /// a brand-new release off the shelf until it has been rated this often.
    static let popularMinimumVotes = 300

    /// The language a title on a decade's shelf was made in.
    static let shelfLanguage = "en"

    /// The most providers named in one discover request.
    static let maximumProviders = 20
    /// News, soap and talk shows: on the air daily, so they crowd the top of
    /// TMDB's popularity order without being what a watchlist is for.
    private static let dailyShowGenres = "10763,10766,10767"

    /// One page of TMDB's discover list: titles of one kind that a United
    /// States subscription includes, in the order asked for.
    private func discover(
        _ mediaType: MediaType,
        providerIDs: Set<Int>,
        sortedBy order: String,
        filters: [URLQueryItem] = [],
        excludingAnimation: Bool = false
    ) async throws -> [TitleSummary] {
        var query =
            [
                Self.language,
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "sort_by", value: order),
                URLQueryItem(name: "include_adult", value: "false"),
                URLQueryItem(name: "watch_region", value: "US"),
                // "flatrate" is TMDB's word for included with a subscription.
                URLQueryItem(name: "with_watch_monetization_types", value: "flatrate"),
            ] + filters
        let providers = providerIDs.filter { $0 > 0 }.sorted().prefix(Self.maximumProviders)
        if !providers.isEmpty {
            // "|" between numbers means any one of them.
            query.append(
                URLQueryItem(
                    name: "with_watch_providers",
                    value: providers.map(String.init).joined(separator: "|")))
        }
        // A comma between numbers leaves out a title with any one of them.
        var excluded: [String] = mediaType == .tv ? [Self.dailyShowGenres] : []
        if excludingAnimation {
            excluded.append(String(Genre.animationID))
        }
        if !excluded.isEmpty {
            query.append(
                URLQueryItem(name: "without_genres", value: excluded.joined(separator: ",")))
        }
        // Discover items do not state a media type; the path does.
        return try await get(
            "/discover/\(mediaType.rawValue)", query: query, as: TMDBListResponse.self
        )
        .summaries(defaultMediaType: mediaType)
    }

    /// Two lists taken in turn, first with first, up to the list limit. What
    /// is left of the longer list follows.
    static func interleaved(_ first: [TitleSummary], _ second: [TitleSummary])
        -> [TitleSummary]
    {
        var result: [TitleSummary] = []
        for index in 0..<max(first.count, second.count) {
            if index < first.count { result.append(first[index]) }
            if index < second.count { result.append(second[index]) }
        }
        return Array(result.prefix(ResponseLimits.listItems))
    }

    private func movieList(_ path: String) async throws -> [TitleSummary] {
        try await get(
            path,
            query: [Self.language, Self.region, URLQueryItem(name: "page", value: "1")],
            as: TMDBListResponse.self
        )
        .summaries(defaultMediaType: .movie)
    }

    private func get<Response: Decodable>(
        _ path: String,
        query: [URLQueryItem],
        as responseType: Response.Type
    ) async throws -> Response {
        var components = URLComponents()
        components.scheme = "https"
        components.host = Self.host
        components.path = "/3" + path
        if !query.isEmpty {
            components.queryItems = query
        }
        // URLComponents leaves "+" alone, and servers read it as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw TitleCatalogError.unavailable }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(readToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            // The underlying error is dropped on purpose. It can describe the
            // request, and nothing raw from the network reaches the viewer.
            throw TitleCatalogError.unavailable
        }

        switch response.statusCode {
        case 200: break
        case 401, 403: throw TitleCatalogError.unauthorized
        case 404: throw TitleCatalogError.notFound
        default: throw TitleCatalogError.unavailable
        }

        // JSONDecoder does not check the encoding of values it skips, so the
        // whole body is checked here: it must be valid UTF-8, not only the
        // fields that are read.
        guard data.count <= ResponseLimits.bodyBytes,
            String(validating: data, as: UTF8.self) != nil
        else {
            throw TitleCatalogError.malformedResponse
        }
        do {
            return try JSONDecoder().decode(responseType, from: data)
        } catch {
            throw TitleCatalogError.malformedResponse
        }
    }
}

extension TMDBTitleCatalog: CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable
{
    public var description: String { "TMDBTitleCatalog(redacted)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: [:]) }
}
