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

    /// Movies now playing in theaters in the United States.
    func nowPlaying() async throws -> [TitleSummary]

    /// Movies coming soon to theaters in the United States.
    func upcoming() async throws -> [TitleSummary]

    /// Everything the Detail screen needs for one title.
    func detail(tmdbID: Int, mediaType: MediaType) async throws -> TitleDetail
}
