import Foundation

/// A movie or TV show as it appears in a list: a search result or a card on a
/// Discover shelf.
public struct TitleSummary: Hashable, Identifiable, Sendable {
    public let tmdbID: Int
    public let mediaType: MediaType
    public let title: String
    public let overview: String?
    /// The TMDB poster path. Build a URL with `TMDBImage`.
    public let posterPath: String?
    /// The TMDB backdrop path. Build a URL with `TMDBImage`.
    public let backdropPath: String?
    /// The year of the theatrical release or first air date.
    public let releaseYear: Int?

    /// Movies and TV shows are numbered separately on TMDB, so the media type
    /// is part of the identity.
    public var id: String { "\(mediaType.rawValue)/\(tmdbID)" }

    public init(
        tmdbID: Int,
        mediaType: MediaType,
        title: String,
        overview: String? = nil,
        posterPath: String? = nil,
        backdropPath: String? = nil,
        releaseYear: Int? = nil
    ) {
        self.tmdbID = tmdbID
        self.mediaType = mediaType
        self.title = title
        self.overview = overview
        self.posterPath = posterPath
        self.backdropPath = backdropPath
        self.releaseYear = releaseYear
    }
}

/// Everything the Detail screen shows about a title, apart from scores and
/// links into streaming apps, which come from other services.
public struct TitleDetail: Hashable, Sendable {
    public let summary: TitleSummary
    public let genres: [String]
    /// The running time of a movie, or of a typical episode of a TV show.
    public let runtimeMinutes: Int?
    /// The number of seasons. `nil` for a movie.
    public let numberOfSeasons: Int?
    /// The IMDb identifier, such as `tt0133093`. OMDb looks scores up by it.
    public let imdbID: String?
    /// The TMDB path of the title's logo art, when an English one exists.
    public let logoPath: String?
    public let cast: [CastMember]
    public let trailer: Trailer?
    /// Where the title can be watched in the United States.
    public let availability: WatchAvailability

    public init(
        summary: TitleSummary,
        genres: [String] = [],
        runtimeMinutes: Int? = nil,
        numberOfSeasons: Int? = nil,
        imdbID: String? = nil,
        logoPath: String? = nil,
        cast: [CastMember] = [],
        trailer: Trailer? = nil,
        availability: WatchAvailability = .none
    ) {
        self.summary = summary
        self.genres = genres
        self.runtimeMinutes = runtimeMinutes
        self.numberOfSeasons = numberOfSeasons
        self.imdbID = imdbID
        self.logoPath = logoPath
        self.cast = cast
        self.trailer = trailer
        self.availability = availability
    }
}

public struct CastMember: Hashable, Identifiable, Sendable {
    /// The TMDB person identifier.
    public let id: Int
    public let name: String
    public let character: String?
    public let profilePath: String?

    public init(id: Int, name: String, character: String? = nil, profilePath: String? = nil) {
        self.id = id
        self.name = name
        self.character = character
        self.profilePath = profilePath
    }
}

public struct Trailer: Hashable, Sendable {
    public let name: String
    /// The YouTube video identifier. It is validated, and it is not a URL.
    public let youTubeKey: String

    public init(name: String, youTubeKey: String) {
        self.name = name
        self.youTubeKey = youTubeKey
    }
}

/// A streaming service, as TMDB and JustWatch identify it.
public struct WatchProvider: Hashable, Identifiable, Sendable {
    /// The TMDB watch-provider identifier. The "my services" selection stores
    /// these.
    public let id: Int
    public let name: String
    public let logoPath: String?

    public init(id: Int, name: String, logoPath: String? = nil) {
        self.id = id
        self.name = name
        self.logoPath = logoPath
    }
}

/// Where a title can be watched, grouped the way the Detail screen shows it.
/// The data is supplied by JustWatch and requires the JustWatch credit.
public struct WatchAvailability: Hashable, Sendable {
    /// Included with a subscription.
    public let subscription: [WatchProvider]
    /// Free, with or without ads.
    public let free: [WatchProvider]
    public let rent: [WatchProvider]
    public let buy: [WatchProvider]

    public static let none = WatchAvailability()

    public var isEmpty: Bool {
        subscription.isEmpty && free.isEmpty && rent.isEmpty && buy.isEmpty
    }

    public init(
        subscription: [WatchProvider] = [],
        free: [WatchProvider] = [],
        rent: [WatchProvider] = [],
        buy: [WatchProvider] = []
    ) {
        self.subscription = subscription
        self.free = free
        self.rent = rent
        self.buy = buy
    }
}
