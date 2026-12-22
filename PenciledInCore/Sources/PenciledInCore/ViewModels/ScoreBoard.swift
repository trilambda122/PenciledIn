import Foundation
import Observation

/// The scores the screens know so far, shared by the Watchlist, Discover and
/// Search so a title's scores are fetched once however it is reached.
///
/// Scores are fetched for the poster focus rests on, not for every poster, to
/// keep within OMDb's daily quota.
@MainActor
@Observable
public final class ScoreBoard {
    private var known: [String: Scores] = [:]

    private let source: any TitleScoreSource
    private let pause: Duration

    /// - Parameter pause: How long focus must rest on a poster before its
    ///   scores are fetched, so moving across a row costs nothing.
    public init(
        source: any TitleScoreSource = NoScoreSource(),
        pause: Duration = .milliseconds(350)
    ) {
        self.source = source
        self.pause = pause
    }

    /// The scores for a title, if they have been fetched. `titleID` is
    /// "movie/603" or "tv/1396".
    public func scores(for titleID: String) -> Scores? {
        known[titleID]
    }

    /// Fetches a title's scores once focus has rested on it. The screen runs
    /// this in a task tied to the focused poster, so moving on cancels it.
    public func load(tmdbID: Int, mediaType: MediaType) async {
        let titleID = "\(mediaType.rawValue)/\(tmdbID)"
        guard known[titleID] == nil else { return }
        do {
            try await Task.sleep(for: pause)
        } catch {
            return
        }
        // A failure records nothing, so the next visit tries again.
        if let scores = await source.scores(tmdbID: tmdbID, mediaType: mediaType) {
            known[titleID] = scores
        }
    }

    /// Fetches a title's scores at once, for the Detail screen, where the
    /// viewer has chosen the title rather than passed over it.
    public func loadNow(tmdbID: Int, mediaType: MediaType) async {
        let titleID = "\(mediaType.rawValue)/\(tmdbID)"
        guard known[titleID] == nil else { return }
        if let scores = await source.scores(tmdbID: tmdbID, mediaType: mediaType) {
            known[titleID] = scores
        }
    }
}
