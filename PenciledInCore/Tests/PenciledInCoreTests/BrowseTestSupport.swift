import Foundation

@testable import PenciledInCore

/// A catalog for the Discover and Search tests. It answers from tables,
/// records what was asked, and can be told to fail.
actor FakeBrowseCatalog: TitleCatalog {
    enum Call: Hashable {
        /// Popular on streaming, with the provider numbers asked for.
        case popular(Set<Int>)
        /// The best of a genre and decade, with the provider numbers asked
        /// for.
        case topRated(MediaType, Genre, Decade, Set<Int>)
        case trending
        case nowPlaying
        case upcoming
        case search(String)
    }

    private var shelves: [Call: [TitleSummary]]
    /// The answer to a popular-on-streaming request with no answer of its
    /// own in `shelves`.
    private var popular: [TitleSummary]
    /// The answers to best-of-a-decade requests with no answer of their own
    /// in `shelves`, whatever the genre, decade and services.
    private var topRated: [MediaType: [TitleSummary]]
    private var searchResults: [String: [TitleSummary]]
    private var failing: Set<Call>
    private(set) var calls: [Call] = []

    init(
        popular: [TitleSummary] = [],
        topRatedMovies: [TitleSummary] = [],
        topRatedShows: [TitleSummary] = [],
        trending: [TitleSummary] = [],
        nowPlaying: [TitleSummary] = [],
        upcoming: [TitleSummary] = [],
        searchResults: [String: [TitleSummary]] = [:],
        failing: Set<Call> = []
    ) {
        self.shelves = [.trending: trending, .nowPlaying: nowPlaying, .upcoming: upcoming]
        self.popular = popular
        self.topRated = [.movie: topRatedMovies, .tv: topRatedShows]
        self.searchResults = searchResults
        self.failing = failing
    }

    func fail(_ call: Call) { failing.insert(call) }
    func stopFailing(_ call: Call) { failing.remove(call) }
    func setShelf(_ call: Call, to titles: [TitleSummary]) { shelves[call] = titles }

    func count(of call: Call) -> Int { calls.count { $0 == call } }
    var searches: [String] {
        calls.compactMap { if case .search(let query) = $0 { query } else { nil } }
    }

    private var isHolding = false
    private var held: [CheckedContinuation<Void, Never>] = []

    /// Makes every request wait until `releaseAnswers()`.
    func holdAnswers() { isHolding = true }

    func releaseAnswers() {
        isHolding = false
        for waiting in held {
            waiting.resume()
        }
        held = []
    }

    private func answer(_ call: Call) async throws -> [TitleSummary] {
        calls.append(call)
        await Task.yield()
        if isHolding {
            await withCheckedContinuation { held.append($0) }
        }
        if failing.contains(call) {
            throw TitleCatalogError.unavailable
        }
        if case .search(let query) = call {
            return searchResults[query] ?? []
        }
        if case .topRated(let mediaType, _, _, _) = call {
            return shelves[call] ?? topRated[mediaType] ?? []
        }
        if case .popular = call {
            return shelves[call] ?? popular
        }
        return shelves[call] ?? []
    }

    func search(_ query: String) async throws -> [TitleSummary] {
        try await answer(.search(query))
    }
    func trendingThisWeek() async throws -> [TitleSummary] { try await answer(.trending) }
    func popularOnStreaming(providerIDs: Set<Int>) async throws -> [TitleSummary] {
        try await answer(.popular(providerIDs))
    }
    func topRated(
        _ mediaType: MediaType, genre: Genre, in decade: Decade, providerIDs: Set<Int>
    ) async throws -> [TitleSummary] {
        try await answer(.topRated(mediaType, genre, decade, providerIDs))
    }
    func nowPlaying() async throws -> [TitleSummary] { try await answer(.nowPlaying) }
    func upcoming() async throws -> [TitleSummary] { try await answer(.upcoming) }

    func detail(tmdbID: Int, mediaType: MediaType) async throws -> TitleDetail {
        throw TitleCatalogError.notFound
    }
    func availability(tmdbID: Int, mediaType: MediaType) async throws -> WatchAvailability {
        .none
    }
    func imdbID(tmdbID: Int, mediaType: MediaType) async throws -> String? { nil }
}

enum SampleTitles {
    static let matrix = TitleSummary(
        tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: "/matrix.jpg",
        releaseYear: 1999)
    static let reloaded = TitleSummary(
        tmdbID: 604, mediaType: .movie, title: "The Matrix Reloaded", releaseYear: 2003)
    static let breakingBad = TitleSummary(
        tmdbID: 1396, mediaType: .tv, title: "Breaking Bad", posterPath: "/bb.jpg",
        releaseYear: 2008)
    static let undated = TitleSummary(tmdbID: 77, mediaType: .tv, title: "Untitled Project")
    /// A TV show that shares its number with The Matrix, as TMDB allows.
    static let tv603 = TitleSummary(tmdbID: 603, mediaType: .tv, title: "Another 603")
}
