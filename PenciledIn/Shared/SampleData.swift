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

        /// Dependencies on an in-memory store, for previews.
        static func dependencies(seeded: Bool = true, includePosters: Bool = false)
            -> AppDependencies
        {
            guard let container = try? PenciledInSchema.makeContainer(storage: .inMemory) else {
                fatalError("Could not create the preview model container")
            }
            if seeded {
                seed(container, includePosters: includePosters)
            }
            return AppDependencies(modelContainer: container, catalog: SampleTitleCatalog())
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
        ]

        func availability(tmdbID: Int, mediaType: MediaType) async throws -> WatchAvailability {
            Self.availabilityByTitleID["\(mediaType.rawValue)/\(tmdbID)"] ?? .none
        }

        func search(_ query: String) async throws -> [TitleSummary] { [] }
        func trendingThisWeek() async throws -> [TitleSummary] { [] }
        func nowPlaying() async throws -> [TitleSummary] { [] }
        func upcoming() async throws -> [TitleSummary] { [] }
        func detail(tmdbID: Int, mediaType: MediaType) async throws -> TitleDetail {
            throw TitleCatalogError.notFound
        }
    }
#endif
