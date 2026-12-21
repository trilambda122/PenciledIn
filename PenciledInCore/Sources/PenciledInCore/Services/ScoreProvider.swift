import Foundation

/// Why scores could not be fetched. None carries text from the web service.
public enum ScoreProviderError: Error, Equatable, Sendable {
    /// The service could not be reached, timed out, or reported a failure.
    case unavailable
    /// The service rejected the API key, or the day's requests are used up.
    /// OMDb answers both the same way.
    case unauthorized
    /// The response was not what the service documents. It was discarded.
    case malformedResponse
}

/// The source of review scores, looked up by IMDb identifier. OMDb is the
/// implementation; tests substitute a fake.
public protocol ScoreProvider: Sendable {
    /// The scores for a title. A title the service does not know has no
    /// scores, which is `Scores.none`, not an error.
    func scores(imdbID: String) async throws -> Scores
}

/// The provider used when the app has no OMDb key. Every call reports the key
/// as rejected, so posters simply show no scores.
public struct UnconfiguredScoreProvider: ScoreProvider {
    public init() {}

    public func scores(imdbID: String) async throws -> Scores {
        throw ScoreProviderError.unauthorized
    }
}
