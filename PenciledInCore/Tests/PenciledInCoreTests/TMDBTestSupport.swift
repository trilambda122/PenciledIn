import Foundation
import Testing

@testable import PenciledInCore

/// Loads a saved sample response. Fixtures hold real responses with no key.
enum Fixture {
    static func omdb(_ name: String) throws -> Data {
        let url = try #require(
            Bundle.module.url(
                forResource: name, withExtension: "json", subdirectory: "Fixtures/omdb"),
            "Missing fixture omdb/\(name).json")
        return try Data(contentsOf: url)
    }

    static func streaming(_ name: String) throws -> Data {
        let url = try #require(
            Bundle.module.url(
                forResource: name, withExtension: "json", subdirectory: "Fixtures/streaming"),
            "Missing fixture streaming/\(name).json")
        return try Data(contentsOf: url)
    }

    static func tmdb(_ name: String) throws -> Data {
        let url = try #require(
            Bundle.module.url(
                forResource: name, withExtension: "json", subdirectory: "Fixtures/tmdb"),
            "Missing fixture tmdb/\(name).json")
        return try Data(contentsOf: url)
    }
}

/// Stands in for the network. It records every request and answers each one
/// the same way.
actor FakeHTTPTransport: HTTPTransport {
    enum Reply: Sendable {
        case response(status: Int, body: Data)
        case urlError(URLError.Code)
        case cancellation
    }

    private(set) var requests: [URLRequest] = []
    private let reply: Reply
    /// Answers for particular URL paths, in place of `reply`.
    private let repliesByPath: [String: Reply]

    init(_ reply: Reply, byPath repliesByPath: [String: Reply] = [:]) {
        self.reply = reply
        self.repliesByPath = repliesByPath
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        switch repliesByPath[request.url?.path ?? ""] ?? reply {
        case .response(let status, let body):
            guard let url = request.url,
                let response = HTTPURLResponse(
                    url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)
            else { throw URLError(.badURL) }
            return (body, response)
        case .urlError(let code):
            throw URLError(code)
        case .cancellation:
            throw CancellationError()
        }
    }
}

/// A made-up token. A real key must never appear in a test.
let testToken = "tmdb-test-token"

/// A TMDB catalog whose every request gets the given answer.
func makeCatalog(
    status: Int = 200,
    body: Data
) -> (catalog: TMDBTitleCatalog, transport: FakeHTTPTransport) {
    let transport = FakeHTTPTransport(.response(status: status, body: body))
    return (TMDBTitleCatalog(readToken: testToken, transport: transport), transport)
}

func json(_ object: Any) throws -> Data {
    try JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed])
}

/// Every call the catalog offers, so one test can run against all of them.
enum CatalogCall: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case search, trendingThisWeek, popularOnStreaming, topRatedMovies, topRatedShows
    case nowPlaying, upcoming
    case movieDetail, tvDetail
    case movieAvailability, tvAvailability
    case movieIMDbID, tvIMDbID

    var testDescription: String { rawValue }

    /// Whether the call returns a list of titles.
    var isList: Bool {
        switch self {
        case .search, .trendingThisWeek, .popularOnStreaming, .nowPlaying, .upcoming: true
        case .topRatedMovies, .topRatedShows: true
        case .movieDetail, .tvDetail, .movieAvailability, .tvAvailability: false
        case .movieIMDbID, .tvIMDbID: false
        }
    }

    /// The title a single-title call asks for.
    var tmdbID: Int {
        switch self {
        case .tvDetail, .tvAvailability, .tvIMDbID: 1396
        default: 603
        }
    }

    func perform(on catalog: any TitleCatalog) async throws {
        switch self {
        case .search: _ = try await catalog.search("matrix")
        case .trendingThisWeek: _ = try await catalog.trendingThisWeek()
        case .popularOnStreaming: _ = try await catalog.popularOnStreaming(providerIDs: [8])
        case .topRatedMovies:
            _ = try await catalog.topRated(
                .movie, genre: .sciFiFantasy, in: .eighties, providerIDs: [8])
        case .topRatedShows:
            _ = try await catalog.topRated(.tv, genre: .comedy, in: .older, providerIDs: [])
        case .nowPlaying: _ = try await catalog.nowPlaying()
        case .upcoming: _ = try await catalog.upcoming()
        case .movieDetail: _ = try await catalog.detail(tmdbID: 603, mediaType: .movie)
        case .tvDetail: _ = try await catalog.detail(tmdbID: 1396, mediaType: .tv)
        case .movieAvailability: _ = try await catalog.availability(tmdbID: 603, mediaType: .movie)
        case .tvAvailability: _ = try await catalog.availability(tmdbID: 1396, mediaType: .tv)
        case .movieIMDbID: _ = try await catalog.imdbID(tmdbID: 603, mediaType: .movie)
        case .tvIMDbID: _ = try await catalog.imdbID(tmdbID: 1396, mediaType: .tv)
        }
    }
}

/// The query items of a request, by name.
func queryItems(of request: URLRequest) throws -> [String: String] {
    let url = try #require(request.url)
    let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
    var items: [String: String] = [:]
    for item in components.queryItems ?? [] {
        #expect(items[item.name] == nil, "Query item \(item.name) appears twice")
        items[item.name] = item.value
    }
    return items
}
