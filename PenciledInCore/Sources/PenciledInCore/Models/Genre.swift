import Foundation

/// A genre shelf on Discover, shown when a decade is selected, in the order
/// the shelves appear.
///
/// TMDB names genres differently for movies and for TV shows: a TV show is
/// "Sci-Fi & Fantasy" where a movie is "Science Fiction" or "Fantasy". Each
/// case here covers both.
public enum Genre: String, CaseIterable, Identifiable, Sendable {
    case comedy
    case drama
    case crime
    case sciFiFantasy
    case actionAdventure
    case animation

    public var id: String { rawValue }

    /// The heading of the genre's shelf.
    public var title: String {
        switch self {
        case .comedy: "Comedy"
        case .drama: "Drama"
        case .crime: "Crime"
        case .sciFiFantasy: "Sci-Fi & Fantasy"
        case .actionAdventure: "Action & Adventure"
        case .animation: "Animation"
        }
    }

    /// TMDB's number for the Animation genre, the same for movies and TV.
    static let animationID = 16

    /// TMDB's genre numbers for this genre. A title with any one of them
    /// belongs. Confirmed against `/genre/movie/list` and `/genre/tv/list`
    /// on 2026-12-28.
    public func tmdbGenreIDs(for mediaType: MediaType) -> [Int] {
        switch (self, mediaType) {
        case (.comedy, _): [35]
        case (.drama, _): [18]
        case (.crime, _): [80]
        case (.animation, _): [Self.animationID]
        case (.sciFiFantasy, .tv): [10765]
        // Science Fiction, Fantasy.
        case (.sciFiFantasy, .movie): [878, 14]
        case (.actionAdventure, .tv): [10759]
        // Action, Adventure.
        case (.actionAdventure, .movie): [28, 12]
        }
    }
}
