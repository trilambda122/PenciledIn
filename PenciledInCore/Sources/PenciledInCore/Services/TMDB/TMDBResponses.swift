import Foundation

// The shapes of TMDB's JSON, and the conversion to the app's own types.
// Everything here is untrusted input: each value is checked and bounded on its
// way through, and anything unusable is dropped.

/// A page of titles: search results or a Discover list.
struct TMDBListResponse: Decodable {
    let results: LossyList<TMDBListItem>

    /// The usable movies and TV shows, without repeats, up to the list limit.
    ///
    /// - Parameter defaultMediaType: The type to assume when an item does not
    ///   state one. The movie lists do not; search and trending do.
    func summaries(defaultMediaType: MediaType?) -> [TitleSummary] {
        var seen: Set<String> = []
        var summaries: [TitleSummary] = []
        for item in results.elements {
            guard summaries.count < ResponseLimits.listItems else { break }
            guard let summary = item.summary(defaultMediaType: defaultMediaType),
                seen.insert(summary.id).inserted
            else { continue }
            summaries.append(summary)
        }
        return summaries
    }
}

struct TMDBListItem: Decodable {
    let id: Int
    let mediaType: String?
    let title: String?
    let name: String?
    let overview: String?
    let posterPath: String?
    let backdropPath: String?
    let releaseDate: String?
    let firstAirDate: String?

    enum CodingKeys: String, CodingKey {
        case id, title, name, overview
        case mediaType = "media_type"
        case posterPath = "poster_path"
        case backdropPath = "backdrop_path"
        case releaseDate = "release_date"
        case firstAirDate = "first_air_date"
    }

    /// `nil` for people, unknown media types, and items without a usable
    /// identifier or title.
    func summary(defaultMediaType: MediaType?) -> TitleSummary? {
        let resolvedType: MediaType?
        if let mediaType {
            resolvedType = MediaType(rawValue: mediaType)
        } else {
            resolvedType = defaultMediaType
        }
        guard let resolvedType, id > 0 else { return nil }

        // Movies carry `title` and `release_date`; TV shows carry `name` and
        // `first_air_date`.
        let rawTitle = resolvedType == .movie ? title : name
        let rawDate = resolvedType == .movie ? releaseDate : firstAirDate
        guard let title = ResponseSanitizer.text(rawTitle, maxLength: ResponseLimits.titleLength)
        else { return nil }

        return TitleSummary(
            tmdbID: id,
            mediaType: resolvedType,
            title: title,
            overview: ResponseSanitizer.text(overview, maxLength: ResponseLimits.overviewLength),
            posterPath: ResponseSanitizer.imagePath(posterPath),
            backdropPath: ResponseSanitizer.imagePath(backdropPath),
            releaseYear: ResponseSanitizer.year(rawDate)
        )
    }
}

/// One movie or TV show with the appended credits, videos, availability,
/// external identifiers, and images.
struct TMDBDetailResponse: Decodable {
    let id: Int
    let title: String?
    let name: String?
    let overview: String?
    let posterPath: String?
    let backdropPath: String?
    let releaseDate: String?
    let firstAirDate: String?
    let runtime: Int?
    let episodeRunTime: LossyList<Int>?
    let numberOfSeasons: Int?
    let imdbID: String?
    let genres: LossyList<Genre>?
    let credits: Credits?
    let videos: Videos?
    let watchProviders: WatchProviders?
    let externalIDs: ExternalIDs?
    let images: Images?

    enum CodingKeys: String, CodingKey {
        case id, title, name, overview, runtime, genres, credits, videos, images
        case posterPath = "poster_path"
        case backdropPath = "backdrop_path"
        case releaseDate = "release_date"
        case firstAirDate = "first_air_date"
        case episodeRunTime = "episode_run_time"
        case numberOfSeasons = "number_of_seasons"
        case imdbID = "imdb_id"
        case watchProviders = "watch/providers"
        case externalIDs = "external_ids"
    }

    struct Genre: Decodable {
        let name: String
    }

    struct Credits: Decodable {
        let cast: LossyList<Cast>?
    }

    struct Cast: Decodable {
        let id: Int
        let name: String
        let character: String?
        let profilePath: String?

        enum CodingKeys: String, CodingKey {
            case id, name, character
            case profilePath = "profile_path"
        }
    }

    struct Videos: Decodable {
        let results: LossyList<Video>?
    }

    struct Video: Decodable {
        let name: String
        let key: String
        let site: String
        let type: String
        let official: Bool?
    }

    struct WatchProviders: Decodable {
        let results: Countries?
    }

    /// Only the United States is read. The other countries are never decoded.
    struct Countries: Decodable {
        let unitedStates: Country?

        enum CodingKeys: String, CodingKey {
            case unitedStates = "US"
        }
    }

    /// The response also carries a `link` to a web page. It is deliberately
    /// not read: no link from a web service is ever opened.
    struct Country: Decodable {
        let flatrate: LossyList<Provider>?
        let free: LossyList<Provider>?
        let ads: LossyList<Provider>?
        let rent: LossyList<Provider>?
        let buy: LossyList<Provider>?
    }

    struct Provider: Decodable {
        let providerID: Int
        let providerName: String
        let logoPath: String?
        let displayPriority: Int?

        enum CodingKeys: String, CodingKey {
            case providerID = "provider_id"
            case providerName = "provider_name"
            case logoPath = "logo_path"
            case displayPriority = "display_priority"
        }
    }

    struct ExternalIDs: Decodable {
        let imdbID: String?

        enum CodingKeys: String, CodingKey {
            case imdbID = "imdb_id"
        }
    }

    struct Images: Decodable {
        let logos: LossyList<Logo>?
    }

    struct Logo: Decodable {
        let filePath: String
        let language: String?

        enum CodingKeys: String, CodingKey {
            case filePath = "file_path"
            case language = "iso_639_1"
        }
    }

    /// The detail for the title that was asked for, or `nil` if the response
    /// describes a different title or has no usable title text.
    func detail(tmdbID: Int, mediaType: MediaType) -> TitleDetail? {
        guard id == tmdbID else { return nil }
        let rawTitle = mediaType == .movie ? title : name
        let rawDate = mediaType == .movie ? releaseDate : firstAirDate
        guard let title = ResponseSanitizer.text(rawTitle, maxLength: ResponseLimits.titleLength)
        else { return nil }

        let summary = TitleSummary(
            tmdbID: id,
            mediaType: mediaType,
            title: title,
            overview: ResponseSanitizer.text(overview, maxLength: ResponseLimits.overviewLength),
            posterPath: ResponseSanitizer.imagePath(posterPath),
            backdropPath: ResponseSanitizer.imagePath(backdropPath),
            releaseYear: ResponseSanitizer.year(rawDate)
        )

        let rawRuntime = mediaType == .movie ? runtime : episodeRunTime?.elements.first
        let seasons = mediaType == .tv ? numberOfSeasons : nil

        return TitleDetail(
            summary: summary,
            genres: mappedGenres,
            runtimeMinutes: rawRuntime.flatMap { (1...1_500).contains($0) ? $0 : nil },
            numberOfSeasons: seasons.flatMap { (1...500).contains($0) ? $0 : nil },
            imdbID: ResponseSanitizer.imdbID(imdbID)
                ?? ResponseSanitizer.imdbID(externalIDs?.imdbID),
            logoPath: mappedLogoPath,
            cast: mappedCast,
            trailer: mappedTrailer,
            availability: watchProviders?.results?.unitedStates?.availability ?? .none
        )
    }

    private var mappedGenres: [String] {
        (genres?.elements ?? [])
            .compactMap { ResponseSanitizer.text($0.name, maxLength: ResponseLimits.nameLength) }
            .prefix(ResponseLimits.genres)
            .map { $0 }
    }

    /// The cast in billing order, one entry per person.
    private var mappedCast: [CastMember] {
        var seen: Set<Int> = []
        var cast: [CastMember] = []
        for member in credits?.cast?.elements ?? [] {
            guard cast.count < ResponseLimits.castMembers else { break }
            guard member.id > 0,
                let name = ResponseSanitizer.text(
                    member.name, maxLength: ResponseLimits.nameLength),
                seen.insert(member.id).inserted
            else { continue }
            cast.append(
                CastMember(
                    id: member.id,
                    name: name,
                    character: ResponseSanitizer.text(
                        member.character, maxLength: ResponseLimits.nameLength),
                    profilePath: ResponseSanitizer.imagePath(member.profilePath)
                ))
        }
        return cast
    }

    /// A YouTube trailer, preferring one the studio published.
    private var mappedTrailer: Trailer? {
        let trailers = (videos?.results?.elements ?? []).filter {
            $0.site == "YouTube" && $0.type == "Trailer"
        }
        let ordered = trailers.filter { $0.official == true } + trailers
        for video in ordered {
            if let key = ResponseSanitizer.youTubeKey(video.key),
                let name = ResponseSanitizer.text(video.name, maxLength: ResponseLimits.nameLength)
            {
                return Trailer(name: name, youTubeKey: key)
            }
        }
        return nil
    }

    /// The first usable logo, preferring English over art with no language.
    /// TMDB lists logos best first.
    private var mappedLogoPath: String? {
        let logos = images?.logos?.elements ?? []
        let english = logos.filter { $0.language == "en" }
        let neutral = logos.filter { $0.language == nil }
        return (english + neutral).lazy.compactMap { ResponseSanitizer.imagePath($0.filePath) }
            .first
    }
}

extension TMDBDetailResponse.Country {
    /// The country's providers, grouped the way the app shows them.
    var availability: WatchAvailability {
        WatchAvailability(
            subscription: Self.providers(flatrate?.elements ?? []),
            free: Self.providers((free?.elements ?? []) + (ads?.elements ?? [])),
            rent: Self.providers(rent?.elements ?? []),
            buy: Self.providers(buy?.elements ?? [])
        )
    }

    /// One group of providers in TMDB's display order, without repeats.
    private static func providers(_ providers: [TMDBDetailResponse.Provider]) -> [WatchProvider] {
        var seen: Set<Int> = []
        var result: [WatchProvider] = []
        let ordered = providers.sorted {
            ($0.displayPriority ?? .max, $0.providerID) < (
                $1.displayPriority ?? .max, $1.providerID
            )
        }
        for provider in ordered {
            guard result.count < ResponseLimits.providersPerGroup else { break }
            guard provider.providerID > 0,
                let name = ResponseSanitizer.text(
                    provider.providerName, maxLength: ResponseLimits.nameLength),
                seen.insert(provider.providerID).inserted
            else { continue }
            result.append(
                WatchProvider(
                    id: provider.providerID,
                    name: name,
                    logoPath: ResponseSanitizer.imagePath(provider.logoPath)
                ))
        }
        return result
    }
}

/// The answer to a request for one title's availability on its own.
struct TMDBWatchProvidersResponse: Decodable {
    let id: Int
    let results: TMDBDetailResponse.Countries

    /// United States availability for the title that was asked for, or `nil`
    /// if the response describes a different title.
    func availability(tmdbID: Int) -> WatchAvailability? {
        guard id == tmdbID else { return nil }
        return results.unitedStates?.availability ?? WatchAvailability.none
    }
}

/// The response of `/movie/{id}/external_ids` and `/tv/{id}/external_ids`.
struct TMDBExternalIDsResponse: Decodable {
    let id: Int
    let imdbID: String?

    enum CodingKeys: String, CodingKey {
        case id
        case imdbID = "imdb_id"
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        // TMDB sends null for a title with no IMDb page.
        imdbID = try? container.decodeIfPresent(String.self, forKey: .imdbID)
    }
}
