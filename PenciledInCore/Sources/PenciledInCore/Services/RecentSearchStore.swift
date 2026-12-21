import Foundation

/// The last few searches, newest first, so a title can be found again without
/// typing on the remote.
///
/// Recent searches stay on this Apple TV. They are not part of the synced
/// watchlist and are never sent anywhere.
@MainActor
public protocol RecentSearchStore: AnyObject {
    /// The saved searches, newest first.
    func recentSearches() -> [String]

    /// Saves a search at the front of the list. A search already on the list,
    /// in any letter case, moves to the front instead of appearing twice.
    func record(_ query: String)
}

/// The rules every recent-search store applies.
enum RecentSearchRules {
    /// How many searches are kept.
    static let limit = 5
    /// The longest search that is kept.
    static let maximumLength = 60

    /// Tidies a search for saving: surrounding space removed and runs of space
    /// collapsed. `nil` when nothing is left or the search is too long.
    static func normalized(_ query: String) -> String? {
        let words = query.split(whereSeparator: \.isWhitespace)
        let joined = words.joined(separator: " ")
        guard !joined.isEmpty, joined.count <= maximumLength else { return nil }
        return joined
    }

    /// The list after `query` is recorded.
    static func recording(_ query: String, in searches: [String]) -> [String] {
        guard let query = normalized(query) else { return searches }
        let others = searches.filter { $0.caseInsensitiveCompare(query) != .orderedSame }
        return Array(([query] + others).prefix(limit))
    }

    /// Cleans a list read back from storage, which may have been edited or
    /// damaged: tidy each item, drop repeats, keep to the limit.
    static func sanitized(_ stored: [String]) -> [String] {
        var result: [String] = []
        for item in stored {
            guard let item = normalized(item) else { continue }
            if !result.contains(where: { $0.caseInsensitiveCompare(item) == .orderedSame }) {
                result.append(item)
            }
            if result.count == limit { break }
        }
        return result
    }
}

/// Recent searches kept in `UserDefaults`, on this device only.
@MainActor
public final class UserDefaultsRecentSearchStore: RecentSearchStore {
    static let key = "recentSearches"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func recentSearches() -> [String] {
        RecentSearchRules.sanitized(defaults.stringArray(forKey: Self.key) ?? [])
    }

    public func record(_ query: String) {
        defaults.set(RecentSearchRules.recording(query, in: recentSearches()), forKey: Self.key)
    }
}

/// Recent searches kept in memory, for tests and previews.
@MainActor
public final class InMemoryRecentSearchStore: RecentSearchStore {
    private var searches: [String]

    public init(_ searches: [String] = []) {
        self.searches = RecentSearchRules.sanitized(searches)
    }

    public func recentSearches() -> [String] { searches }

    public func record(_ query: String) {
        searches = RecentSearchRules.recording(query, in: searches)
    }
}
