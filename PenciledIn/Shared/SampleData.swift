#if DEBUG
    import Foundation
    import PenciledInCore
    import SwiftData

    /// A sample watchlist for Xcode Previews and UI tests. It never uses the
    /// network apart from poster images in previews, and it is not part of a
    /// release build.
    @MainActor
    enum SampleData {
        struct Title {
            let tmdbID: Int
            let mediaType: MediaType
            let title: String
            let posterPath: String?
            var isWatched = false
        }

        /// Oldest first. The Watchlist shows them newest first.
        static let titles: [Title] = [
            Title(tmdbID: 9001, mediaType: .movie, title: "Northbound", posterPath: nil),
            Title(tmdbID: 9002, mediaType: .tv, title: "Ember Row", posterPath: nil),
            Title(
                tmdbID: 9003, mediaType: .movie, title: "Second Summer", posterPath: nil,
                isWatched: true),
            Title(
                tmdbID: 711, mediaType: .tv, title: "Threat Matrix",
                posterPath: "/xOeA42Rc9EiIe0dGnwywLqYKetG.jpg"),
            Title(
                tmdbID: 604, mediaType: .movie, title: "The Matrix Reloaded",
                posterPath: "/8xEVAe84zlL9rkfYT6dZXero4KK.jpg", isWatched: true),
            Title(tmdbID: 9004, mediaType: .tv, title: "Harbor Lights", posterPath: nil),
            Title(
                tmdbID: 1_170_608, mediaType: .movie, title: "Dune: Part Three",
                posterPath: "/d43fvHQsIMa4kpyhKXw0haEJIvI.jpg"),
            Title(
                tmdbID: 1396, mediaType: .tv, title: "Breaking Bad",
                posterPath: "/anFx9aTOOYqgS3v7x3R84Kz67ly.jpg"),
            Title(
                tmdbID: 603, mediaType: .movie, title: "The Matrix",
                posterPath: "/dXNAPwY7VrqMAo51EKhhCJfaGb5.jpg"),
        ]

        /// Fills an empty store with the sample titles, added a minute apart,
        /// and chooses Netflix and Max as the household's services.
        ///
        /// - Parameter includePosters: Pass `false` in tests, so no poster is
        ///   fetched from the network.
        static func seed(_ container: ModelContainer, includePosters: Bool) {
            var moment = Date(timeIntervalSince1970: 1_800_000_000)
            let store = SwiftDataWatchlistStore(modelContext: container.mainContext) { moment }
            for title in titles {
                moment = moment.addingTimeInterval(60)
                guard
                    let entry = try? store.add(
                        tmdbID: title.tmdbID,
                        mediaType: title.mediaType,
                        title: title.title,
                        posterPath: includePosters ? title.posterPath : nil)
                else { continue }
                if title.isWatched {
                    try? store.setWatched(true, for: entry)
                }
            }
            try? store.setSubscribedProviderIDs([8, 1899])
        }

        /// The newest sample title, as a screen would hand it to Detail.
        static let matrixSummary = TitleSummary(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", releaseYear: 1999)

        /// The recent searches a test or preview starts with.
        static let recentSearches = ["matrix", "harbor"]

        /// Dependencies on an in-memory store, for previews.
        static func dependencies(
            seeded: Bool = true,
            includePosters: Bool = false,
            catalog: (any TitleCatalog)? = nil
        ) -> AppDependencies {
            guard let container = try? PenciledInSchema.makeContainer(storage: .inMemory) else {
                fatalError("Could not create the preview model container")
            }
            if seeded {
                seed(container, includePosters: includePosters)
            }
            return AppDependencies(
                modelContainer: container,
                catalog: catalog ?? SampleTitleCatalog(includePosters: includePosters),
                recentSearches: InMemoryRecentSearchStore(recentSearches),
                scores: SampleScoreSource(),
                streamingLinks: SampleStreamingLinkProvider(),
                linkOpener: NoLinkOpener(),
                cloudAccount: FixedCloudAccountChecker(.available))
        }
    }

    /// A catalog that answers from fixed data, with no network.
    nonisolated struct SampleTitleCatalog: TitleCatalog {
        private static let netflix = WatchProvider(id: 8, name: "Netflix")
        private static let max = WatchProvider(id: 1899, name: "Max")
        private static let hulu = WatchProvider(id: 15, name: "Hulu")
        private static let appleTV = WatchProvider(id: 2, name: "Apple TV Store")

        private static let availabilityByTitleID: [String: WatchAvailability] = [
            "movie/603": WatchAvailability(subscription: [max]),
            "tv/1396": WatchAvailability(subscription: [netflix]),
            "movie/1170608": WatchAvailability(rent: [appleTV], buy: [appleTV]),
            "tv/9004": WatchAvailability(subscription: [hulu]),
            "movie/604": WatchAvailability(subscription: [max]),
            "tv/711": WatchAvailability(subscription: [hulu, netflix]),
            "tv/9002": WatchAvailability(
                subscription: [WatchProvider(id: 531, name: "Paramount Plus")]),
            "movie/9401": WatchAvailability(subscription: [netflix]),
            "tv/9402": WatchAvailability(subscription: [hulu]),
        ]

        func availability(tmdbID: Int, mediaType: MediaType) async throws -> WatchAvailability {
            Self.availabilityByTitleID["\(mediaType.rawValue)/\(tmdbID)"] ?? .none
        }

        /// Pass `false` in tests, so no poster is fetched from the network.
        let includePosters: Bool

        private static func summary(
            _ tmdbID: Int, _ mediaType: MediaType, _ title: String, _ year: Int,
            poster: String? = nil
        ) -> TitleSummary {
            TitleSummary(
                tmdbID: tmdbID, mediaType: mediaType, title: title, posterPath: poster,
                releaseYear: year)
        }

        private static let matrix = summary(
            603, .movie, "The Matrix", 1999, poster: "/dXNAPwY7VrqMAo51EKhhCJfaGb5.jpg")
        private static let reloaded = summary(
            604, .movie, "The Matrix Reloaded", 2003, poster: "/8xEVAe84zlL9rkfYT6dZXero4KK.jpg")
        private static let threatMatrix = summary(
            711, .tv, "Threat Matrix", 2003, poster: "/xOeA42Rc9EiIe0dGnwywLqYKetG.jpg")
        private static let breakingBad = summary(
            1396, .tv, "Breaking Bad", 2008, poster: "/anFx9aTOOYqgS3v7x3R84Kz67ly.jpg")
        private static let dune = summary(
            1_170_608, .movie, "Dune: Part Three", 2026, poster: "/d43fvHQsIMa4kpyhKXw0haEJIvI.jpg")
        private static let harborLights = summary(9004, .tv, "Harbor Lights", 2025)

        /// Every title here has a subscription service in
        /// `availabilityByTitleID`, which is what the shelf's filter reads.
        private static let popular = [
            summary(9401, .movie, "Paper Lanterns", 2026), breakingBad, matrix, harborLights,
            reloaded, threatMatrix, summary(9402, .tv, "Salt Flats", 2025),
        ]
        private static let trending = [
            summary(9101, .movie, "Copper Season", 2026), breakingBad, dune, matrix,
            summary(9102, .tv, "Low Orbit", 2026), threatMatrix,
            summary(9103, .movie, "Signal Fire", 2026), harborLights,
            summary(9104, .tv, "Blue Hour Diner", 2025), summary(9105, .movie, "Verge", 2026),
        ]
        private static let nowPlaying = [
            summary(9201, .movie, "Atlas of Small Things", 2026),
            summary(9202, .movie, "Greywater", 2026), dune,
            summary(9203, .movie, "Lantern Year", 2026),
            summary(9204, .movie, "Static Bloom", 2026), reloaded,
            summary(9205, .movie, "Winterline", 2026), summary(9206, .movie, "Hollow Mile", 2026),
            summary(9207, .movie, "Fathoms", 2026),
        ]
        private static let upcoming = [
            summary(9301, .movie, "The Orchard Road", 2027),
            summary(9302, .movie, "Ninth Tide", 2027),
            summary(9303, .movie, "Night Ferry", 2027),
            summary(9304, .movie, "Understory", 2027),
            summary(9305, .movie, "Kestrel", 2027), summary(9306, .movie, "Quiet Engines", 2027),
            summary(9307, .movie, "Ridgeline", 2027), summary(9308, .movie, "Glasswork", 2027),
        ]

        private func prepared(_ titles: [TitleSummary]) -> [TitleSummary] {
            guard !includePosters else { return titles }
            return titles.map {
                TitleSummary(
                    tmdbID: $0.tmdbID, mediaType: $0.mediaType, title: $0.title,
                    releaseYear: $0.releaseYear)
            }
        }

        /// Every sample title whose name contains the search.
        func search(_ query: String) async throws -> [TitleSummary] {
            var seen: Set<String> = []
            let everything = (Self.trending + Self.nowPlaying + Self.upcoming + Self.popular)
                .filter { seen.insert($0.id).inserted }
            return prepared(everything.filter { $0.title.localizedCaseInsensitiveContains(query) })
        }

        func imdbID(tmdbID: Int, mediaType: MediaType) async throws -> String? { nil }

        func trendingThisWeek() async throws -> [TitleSummary] { prepared(Self.trending) }
        func popularOnStreaming(providerIDs: Set<Int>) async throws -> [TitleSummary] {
            guard !providerIDs.isEmpty else { return prepared(Self.popular) }
            return prepared(
                Self.popular.filter { title in
                    (Self.availabilityByTitleID[title.id]?.subscription ?? [])
                        .contains { providerIDs.contains($0.id) }
                })
        }
        /// The genres of the sample titles that a subscription includes.
        private static let genresByTitleID: [String: Set<Genre>] = [
            "movie/603": [.sciFiFantasy, .actionAdventure],
            "movie/604": [.sciFiFantasy, .actionAdventure],
            "tv/1396": [.drama, .crime],
            "tv/711": [.drama, .actionAdventure],
            "tv/9004": [.drama],
            "movie/9401": [.comedy],
            "tv/9402": [.comedy],
        ]

        /// The sample titles of that kind, genre and decade that a
        /// subscription includes, in the popular shelf's order.
        func topRated(
            _ mediaType: MediaType, genre: Genre, in decade: Decade, providerIDs: Set<Int>
        ) async throws -> [TitleSummary] {
            prepared(
                Self.popular.filter { title in
                    guard title.mediaType == mediaType,
                        Self.genresByTitleID[title.id]?.contains(genre) == true,
                        let year = title.releaseYear, decade.contains(year: year)
                    else { return false }
                    let services = Self.availabilityByTitleID[title.id]?.subscription ?? []
                    return providerIDs.isEmpty
                        || services.contains { providerIDs.contains($0.id) }
                })
        }
        func nowPlaying() async throws -> [TitleSummary] { prepared(Self.nowPlaying) }
        func upcoming() async throws -> [TitleSummary] { prepared(Self.upcoming) }
        /// Names for the sample watchlist's titles that are on no shelf.
        private static let otherTitles: [String: (String, Int)] = [
            "movie/9001": ("Northbound", 2024), "tv/9002": ("Ember Row", 2025),
            "movie/9003": ("Second Summer", 2023),
        ]

        /// The Matrix in full; any other sample title with a few plain facts.
        func detail(tmdbID: Int, mediaType: MediaType) async throws -> TitleDetail {
            let titleID = "\(mediaType.rawValue)/\(tmdbID)"
            let availability = Self.availabilityByTitleID[titleID] ?? .none
            if titleID == Self.matrix.id {
                return TitleDetail(
                    summary: TitleSummary(
                        tmdbID: 603, mediaType: .movie, title: "The Matrix",
                        overview: "The Matrix tells the story of a computer hacker who joins a "
                            + "group of underground insurgents fighting the vast and powerful "
                            + "computers who now rule the earth.",
                        posterPath: includePosters ? Self.matrix.posterPath : nil,
                        backdropPath: includePosters ? "/bFrAd2tAgmuS81EOSrNobqZ0eks.jpg" : nil,
                        releaseYear: 1999),
                    genres: ["Action", "Science Fiction"],
                    runtimeMinutes: 136,
                    imdbID: "tt0133093",
                    logoPath: includePosters ? "/iWxxHjuJ1vCLQcg3iiOMucvbrF1.png" : nil,
                    cast: [
                        CastMember(
                            id: 6384, name: "Keanu Reeves",
                            profilePath: includePosters ? "/8RZLOyYGsoRe9p44q3xin9QkMHv.jpg" : nil),
                        CastMember(id: 2975, name: "Laurence Fishburne"),
                        CastMember(id: 530, name: "Carrie-Anne Moss"),
                        CastMember(id: 1331, name: "Hugo Weaving"),
                    ],
                    trailer: Trailer(name: "Trailer", youTubeKey: "vKQi3bBA1y8"),
                    availability: WatchAvailability(
                        subscription: [Self.max], rent: [Self.appleTV],
                        buy: [Self.appleTV, WatchProvider(id: 10, name: "Amazon Video")]))
            }
            let everything = Self.trending + Self.nowPlaying + Self.upcoming + Self.popular
            if let summary = prepared(everything.filter { $0.id == titleID }).first {
                return TitleDetail(
                    summary: summary, genres: ["Drama"],
                    runtimeMinutes: mediaType == .movie ? 104 : nil,
                    numberOfSeasons: mediaType == .tv ? 2 : nil, availability: availability)
            }
            guard let (title, year) = Self.otherTitles[titleID] else {
                throw TitleCatalogError.notFound
            }
            return TitleDetail(
                summary: TitleSummary(
                    tmdbID: tmdbID, mediaType: mediaType, title: title, releaseYear: year),
                genres: ["Drama"], availability: availability)
        }
    }

    /// Scores from fixed data, with no network. Titles not listed have none.
    nonisolated struct SampleScoreSource: TitleScoreSource {
        private static let scoresByTitleID: [String: Scores] = [
            "movie/603": Scores(imdb: 8.7, rottenTomatoes: 83, metacritic: 73),
            "movie/604": Scores(imdb: 7.2, rottenTomatoes: 74, metacritic: 62),
            "tv/1396": Scores(imdb: 9.5, rottenTomatoes: 96),
            "tv/711": Scores(imdb: 6.8),
            "movie/9101": Scores(imdb: 7.9, rottenTomatoes: 91),
            "tv/9004": Scores(imdb: 8.1, rottenTomatoes: 94),
        ]

        func scores(tmdbID: Int, mediaType: MediaType) async -> Scores? {
            Self.scoresByTitleID["\(mediaType.rawValue)/\(tmdbID)"] ?? Scores.none
        }
    }

    /// Ways to watch from fixed data, with no network. Titles not listed
    /// have none.
    nonisolated struct SampleStreamingLinkProvider: StreamingLinkProvider {
        private static let linksByTitleID: [String: [(String, StreamingAccess, String?)]] = [
            "movie/603": [
                ("hbo", .subscription, "https://play.max.com/movie/the-matrix"),
                ("apple", .rent, "https://tv.apple.com/us/movie/the-matrix/umc.cmc.sample"),
            ],
            "tv/1396": [("netflix", .subscription, "https://www.netflix.com/title/70143836")],
            "tv/9004": [("hulu", .subscription, nil)],
        ]

        func options(tmdbID: Int, mediaType: MediaType) async throws -> [StreamingOption] {
            let allowList = StandardLinkAllowList()
            let links = Self.linksByTitleID["\(mediaType.rawValue)/\(tmdbID)"] ?? []
            return links.compactMap { serviceID, access, link in
                allowList.watchLink(serviceID: serviceID, receivedLink: link).map {
                    StreamingOption(access: access, link: $0)
                }
            }
        }
    }
#endif
