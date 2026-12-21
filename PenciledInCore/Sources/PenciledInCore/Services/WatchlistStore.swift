import Foundation

/// Why a watchlist write was refused.
public enum WatchlistStoreError: Error, Equatable, Sendable {
    /// The title is already on the list.
    case alreadyOnList
    /// The TMDB identifier is not a positive number.
    case invalidTMDBID
    /// The title is empty or only whitespace.
    case emptyTitle
}

/// The only way to change the watchlist.
///
/// Screens read entries through SwiftData queries, so iCloud changes appear
/// automatically. Every write goes through this protocol, where the rules are
/// enforced: a title appears on a list once, and marking a title watched
/// records the date.
@MainActor
public protocol WatchlistStore: AnyObject {
    /// Adds a title to the list.
    ///
    /// - Throws: `WatchlistStoreError.alreadyOnList` if the list already holds
    ///   an entry with the same TMDB identifier and media type.
    @discardableResult
    func add(tmdbID: Int, mediaType: MediaType, title: String, posterPath: String?) throws
        -> WatchlistEntry

    /// Every entry on the list, newest first.
    func entries() throws -> [WatchlistEntry]

    /// The entry for a title, or `nil` if it is not on the list.
    func entry(tmdbID: Int, mediaType: MediaType) throws -> WatchlistEntry?

    /// Marks an entry watched or unwatched.
    ///
    /// Marking watched records the current date. Marking an entry that is
    /// already watched keeps its original date. Marking unwatched clears it.
    func setWatched(_ isWatched: Bool, for entry: WatchlistEntry) throws

    /// Removes an entry from the list.
    func remove(_ entry: WatchlistEntry) throws

    /// Collapses entries that refer to the same title into one.
    ///
    /// iCloud cannot enforce uniqueness, so two Apple TVs that add the same
    /// title while offline each sync an entry. This keeps the oldest entry of
    /// each title, so every device keeps the same one, and removes the rest.
    /// If any copy was watched, the kept entry is watched, with the earliest
    /// watched date.
    ///
    /// - Returns: The number of entries removed.
    @discardableResult
    func removeDuplicateEntries() throws -> Int

    /// The TMDB watch-provider identifiers of the services the household
    /// subscribes to. Empty until one is chosen.
    func subscribedProviderIDs() throws -> Set<Int>

    /// Replaces the "my services" selection.
    func setSubscribedProviderIDs(_ providerIDs: Set<Int>) throws
}
