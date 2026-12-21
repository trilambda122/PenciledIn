import Foundation
import SwiftData

/// One title on the household watchlist.
///
/// A TV show is a single entry, tracked as a whole show.
///
/// CloudKit requires every stored property to be optional or to have a default
/// value, and forbids unique constraints. `WatchlistStore` enforces uniqueness
/// instead, and it is the only place that creates or changes an entry: the
/// initializer and the setters are internal to this package.
@Model
public final class WatchlistEntry {
    /// The identifier of the single list the first build uses.
    public static let defaultListID = "household"

    /// The TMDB identifier. Movies and TV shows are numbered separately on
    /// TMDB, so this identifies a title only together with `mediaType`.
    public internal(set) var tmdbID: Int = 0

    /// The stored form of `mediaType`. Kept as a string so it can be used in
    /// fetch predicates and stays readable in the CloudKit dashboard.
    public internal(set) var mediaTypeRawValue: String = MediaType.movie.rawValue

    public internal(set) var title: String = ""

    /// The TMDB poster path, relative to the TMDB image base URL.
    public internal(set) var posterPath: String?

    public internal(set) var dateAdded: Date = Date.distantPast

    public internal(set) var isWatched: Bool = false

    /// When the title was marked watched. `nil` while it is unwatched.
    public internal(set) var dateWatched: Date?

    /// The list this entry belongs to. The first build has exactly one list;
    /// the identifier exists so per-person lists can be added later.
    public internal(set) var listID: String = "household"

    /// Whether the title is a movie or a TV show.
    ///
    /// A record with an unrecognized stored value reads as a movie.
    public var mediaType: MediaType {
        MediaType(rawValue: mediaTypeRawValue) ?? .movie
    }

    /// Identifies the title: the media type and TMDB identifier together,
    /// such as `movie/603`. It matches `TitleSummary.id`.
    public var titleID: String { "\(mediaTypeRawValue)/\(tmdbID)" }

    init(
        tmdbID: Int,
        mediaType: MediaType,
        title: String,
        posterPath: String?,
        dateAdded: Date,
        listID: String
    ) {
        self.tmdbID = tmdbID
        self.mediaTypeRawValue = mediaType.rawValue
        self.title = title
        self.posterPath = posterPath
        self.dateAdded = dateAdded
        self.listID = listID
    }
}
