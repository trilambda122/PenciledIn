import Foundation
import SwiftData

/// The household's "my services" selection: the streaming services it
/// subscribes to.
///
/// The app keeps one record. CloudKit cannot enforce that, so two Apple TVs
/// that each save a first selection while offline can leave two records.
/// `WatchlistStore` reads the most recently modified one and removes the rest
/// on the next write.
@Model
public final class ServiceSelection {
    /// TMDB watch-provider identifiers of the subscribed services. These are
    /// the `provider_id` values in TMDB's where-to-watch data, so the
    /// "My Services" filter can match them directly.
    public internal(set) var tmdbProviderIDs: [Int] = []

    public internal(set) var dateModified: Date = Date.distantPast

    init(tmdbProviderIDs: [Int], dateModified: Date) {
        self.tmdbProviderIDs = tmdbProviderIDs
        self.dateModified = dateModified
    }
}
