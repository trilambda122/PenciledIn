import Foundation

/// Why the catalog could not answer. These are the only errors a catalog
/// throws, apart from `CancellationError`. None carries text from the web
/// service, so nothing raw can reach the viewer.
public enum TitleCatalogError: Error, Equatable, Sendable {
    /// The service could not be reached, timed out, or reported a failure.
    /// Worth a retry.
    case unavailable
    /// The service rejected the API key.
    case unauthorized
    /// The title does not exist.
    case notFound
    /// The response was not what the service documents. It was discarded.
    case malformedResponse
}

/// The source of title data: search, the Discover shelves, and title detail.
/// TMDB is the implementation; tests substitute a fake.
public protocol TitleCatalog: Sendable {
    /// Movies and TV shows matching a name. An empty query returns no results
    /// without calling the service.
    func search(_ query: String) async throws -> [TitleSummary]

    /// Movies and TV shows trending this week.
    func trendingThisWeek() async throws -> [TitleSummary]

    /// The most popular movies and TV shows included with a subscription in
    /// the United States, mixed together.
    ///
    /// - Parameter providerIDs: The TMDB watch-provider numbers of the
    ///   services to look on. Empty means any subscription service.
    func popularOnStreaming(providerIDs: Set<Int>) async throws -> [TitleSummary]

    /// The best-rated movies, or TV shows, of one genre and decade that a
    /// subscription in the United States includes, best first. A TV show
    /// belongs to the decade it first aired in. Animated titles are listed
    /// under `Genre.animation` only.
    ///
    /// - Parameter providerIDs: The TMDB watch-provider numbers of the
    ///   services to look on. Empty means any subscription service.
    func topRated(
        _ mediaType: MediaType, genre: Genre, in decade: Decade, providerIDs: Set<Int>
    ) async throws -> [TitleSummary]

    /// Movies now playing in theaters in the United States.
    func nowPlaying() async throws -> [TitleSummary]

    /// Movies coming soon to theaters in the United States.
    func upcoming() async throws -> [TitleSummary]

    /// Everything the Detail screen needs for one title.
    func detail(tmdbID: Int, mediaType: MediaType) async throws -> TitleDetail

    /// Where one title can be watched in the United States. A smaller request
    /// than `detail`, for labelling the posters on the Watchlist.
    func availability(tmdbID: Int, mediaType: MediaType) async throws -> WatchAvailability

    /// The IMDb identifier of one title, such as `tt0133093`, which the score
    /// service looks titles up by. `nil` when TMDB has none for the title.
    func imdbID(tmdbID: Int, mediaType: MediaType) async throws -> String?
}

/// The catalog used when the app has no TMDB key. Every call reports the key
/// as rejected, so each screen shows its error state instead of crashing. The
/// saved watchlist still works.
public struct UnconfiguredTitleCatalog: TitleCatalog {
    public init() {}

    public func search(_ query: String) async throws -> [TitleSummary] {
        throw TitleCatalogError.unauthorized
    }

    public func trendingThisWeek() async throws -> [TitleSummary] {
        throw TitleCatalogError.unauthorized
    }

    public func popularOnStreaming(providerIDs: Set<Int>) async throws -> [TitleSummary] {
        throw TitleCatalogError.unauthorized
    }

    public func topRated(
        _ mediaType: MediaType, genre: Genre, in decade: Decade, providerIDs: Set<Int>
    ) async throws -> [TitleSummary] {
        throw TitleCatalogError.unauthorized
    }

    public func nowPlaying() async throws -> [TitleSummary] {
        throw TitleCatalogError.unauthorized
    }

    public func upcoming() async throws -> [TitleSummary] {
        throw TitleCatalogError.unauthorized
    }

    public func detail(tmdbID: Int, mediaType: MediaType) async throws -> TitleDetail {
        throw TitleCatalogError.unauthorized
    }

    public func availability(tmdbID: Int, mediaType: MediaType) async throws -> WatchAvailability {
        throw TitleCatalogError.unauthorized
    }

    public func imdbID(tmdbID: Int, mediaType: MediaType) async throws -> String? {
        throw TitleCatalogError.unauthorized
    }
}
