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
