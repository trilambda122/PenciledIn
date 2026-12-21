import Foundation

/// The kind of title a watchlist entry refers to.
///
/// The raw values match the `media_type` strings TMDB uses, and they are what
/// is stored in iCloud. Do not change them.
public enum MediaType: String, CaseIterable, Codable, Sendable {
    case movie
    case tv
}
