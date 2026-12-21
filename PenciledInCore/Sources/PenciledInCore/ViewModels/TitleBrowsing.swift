import Foundation

/// What Discover and Search share: both show titles from TMDB as poster
/// cards, mark the ones already on the watchlist, and add a title when its
/// card is selected.
@MainActor
public protocol TitleBrowsing: AnyObject {
    /// The list titles are added to.
    var listID: String { get }

    /// A plain message to show when a title could not be added. It never
    /// contains text from an underlying error.
    var errorMessage: String? { get }

    /// Adds a title to the watchlist. Adding one that is already there does
    /// nothing.
    func add(_ title: TitleSummary)

    func dismissError()
}

extension TitleBrowsing {
    /// The identifiers of the titles on the list, for marking cards. The
    /// screen reads the entries through a SwiftData query and passes them in,
    /// so a title added on another Apple TV is marked here too.
    public func titleIDsOnList(_ entries: [WatchlistEntry]) -> Set<String> {
        Set(entries.lazy.filter { $0.listID == self.listID }.map(\.titleID))
    }

    /// The ticket-stub label on a card: "On your list", or nothing.
    public func stub(isOnList: Bool) -> String? {
        isOnList ? "On your list" : nil
    }

    /// The line under a focused card, such as "Movie · 1999".
    public func caption(for title: TitleSummary) -> String {
        let kind = title.mediaType == .movie ? "Movie" : "TV Show"
        guard let year = title.releaseYear else { return kind }
        return "\(kind) · \(year)"
    }

    /// The handwritten note under a focused card that can be added.
    public func note(isOnList: Bool) -> String? {
        isOnList ? nil : "press to add"
    }

    /// What VoiceOver reads for a card, such as "The Matrix, movie, 1999, not
    /// on your list".
    public func accessibilityLabel(for title: TitleSummary, isOnList: Bool) -> String {
        var parts = [title.title, title.mediaType == .movie ? "movie" : "TV show"]
        if let year = title.releaseYear {
            parts.append(String(year))
        }
        parts.append(isOnList ? "on your list" : "not on your list")
        return parts.joined(separator: ", ")
    }

    /// What VoiceOver says selecting a card will do.
    public func accessibilityHint(isOnList: Bool) -> String? {
        isOnList ? nil : "Adds it to your watchlist."
    }
}

/// The one way Discover and Search add a title.
@MainActor
enum WatchlistAddition {
    static let failureMessage = "That title could not be added. Try again."

    /// Adds the title. Returns a message for the viewer on failure, or `nil`
    /// when the title is on the list afterwards.
    static func add(_ title: TitleSummary, to store: any WatchlistStore) -> String? {
        do {
            _ = try store.add(
                tmdbID: title.tmdbID,
                mediaType: title.mediaType,
                title: title.title,
                posterPath: title.posterPath)
            return nil
        } catch WatchlistStoreError.alreadyOnList {
            // It is on the list, which is what the viewer asked for.
            return nil
        } catch {
            return failureMessage
        }
    }

    /// The titles with repeats removed, keeping the first of each. A shelf or
    /// a result grid must not show one title twice.
    static func withoutRepeats(_ titles: [TitleSummary]) -> [TitleSummary] {
        var seen: Set<String> = []
        return titles.filter { seen.insert($0.id).inserted }
    }
}
