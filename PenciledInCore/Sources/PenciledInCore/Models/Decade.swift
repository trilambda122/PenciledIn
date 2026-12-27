import Foundation

/// A decade to browse on Discover, newest first, ending with everything
/// before 1960.
public enum Decade: String, CaseIterable, Identifiable, Sendable {
    case twenties = "2020s"
    case tens = "2010s"
    case aughts = "2000s"
    case nineties = "90s"
    case eighties = "80s"
    case seventies = "70s"
    case sixties = "60s"
    case older

    public var id: String { rawValue }

    /// The label shown on the filter.
    public var title: String {
        self == .older ? "Older" : rawValue
    }

    /// The first year of the decade. `nil` for `older`, which has no start.
    public var firstYear: Int? {
        switch self {
        case .twenties: 2020
        case .tens: 2010
        case .aughts: 2000
        case .nineties: 1990
        case .eighties: 1980
        case .seventies: 1970
        case .sixties: 1960
        case .older: nil
        }
    }

    /// The last year of the decade.
    public var lastYear: Int {
        (firstYear ?? 1950) + 9
    }

    /// Whether a title released, or first aired, in `year` belongs here.
    public func contains(year: Int) -> Bool {
        year <= lastYear && year >= (firstYear ?? Int.min)
    }

    /// The fewest TMDB votes a title needs to be listed among the decade's
    /// best, so that a title a handful of people rated highly does not lead.
    ///
    /// Older titles and TV shows have far fewer votes than recent movies, so
    /// one number does not suit them all. These were chosen from the live
    /// lists on 2026-12-27: see `docs/API-NOTES.md`.
    public func minimumVotes(for mediaType: MediaType) -> Int {
        switch (self, mediaType) {
        case (.twenties, .movie), (.tens, .movie), (.aughts, .movie): 1_000
        case (_, .movie): 300
        case (.twenties, .tv), (.tens, .tv), (.aughts, .tv): 300
        case (.nineties, .tv), (.eighties, .tv), (.seventies, .tv): 100
        case (.sixties, .tv), (.older, .tv): 25
        }
    }
}
