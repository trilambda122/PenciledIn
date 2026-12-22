import Foundation
import Observation

/// One service tile on the Settings screen.
public struct ServiceTile: Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let isSubscribed: Bool

    /// The words under the name. The tile's color is never the only sign.
    public var statusText: String { isSubscribed ? "Subscribed" : "Not selected" }
}

/// One row of the sync card.
public struct SyncRow: Hashable, Identifiable, Sendable {
    public let label: String
    public let value: String

    public var id: String { label }
}

/// The Settings screen: the household's "my services" selection, the sync
/// status, the data credits, and the version.
@MainActor
@Observable
public final class SettingsViewModel {
    /// The credits the data providers require, word for word. See
    /// `docs/DESIGN.md`.
    public static let credits = [
        "This product uses the TMDB API but is not endorsed or certified by TMDB.",
        "Streaming availability is provided by JustWatch.",
        "Ratings are provided by OMDb.",
    ]

    public static let introduction =
        "Choose the services you subscribe to. The My Services filter on your watchlist "
        + "shows only titles you can stream on these."
    public static let syncNote =
        "Your choices sync to every Apple TV signed in to your Apple Account."

    public let appName: String
    /// Such as "Version 1.0".
    public let versionText: String

    /// The TMDB provider identifiers of the household's services.
    public private(set) var subscribedProviderIDs: Set<Int> = []
    /// A plain message to show when a change could not be saved. It never
    /// contains text from an underlying error.
    public private(set) var errorMessage: String?

    private let store: any WatchlistStore
    private let syncStatus: SyncStatus
    private let services: [StreamingService]
    private let now: () -> Date
    private let calendar: Calendar
    private let locale: Locale

    public init(
        store: any WatchlistStore,
        syncStatus: SyncStatus,
        appName: String = "Penciled In",
        version: String?,
        services: [StreamingService] = StandardLinkAllowList.subscriptionServices,
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) {
        self.store = store
        self.syncStatus = syncStatus
        self.appName = appName
        // Digits and dots only, so nothing odd from a build setting shows.
        let cleaned = version.flatMap { $0.wholeMatch(of: /[0-9]{1,4}(\.[0-9]{1,4}){0,3}/) }
        self.versionText = cleaned.map { "Version \($0.output.0)" } ?? "Version unknown"
        self.services = services
        self.now = now
        self.calendar = calendar
        self.locale = locale
    }

    // MARK: My services

    /// Reads the selection from the store. The screen calls this when it
    /// appears and whenever iCloud delivers a change.
    public func refresh() {
        // On failure the last known selection stays in place.
        if let providerIDs = try? store.subscribedProviderIDs() {
            subscribedProviderIDs = providerIDs
        }
    }

    /// The service tiles, in a fixed order. A service counts as subscribed
    /// when any of its plans is in the selection.
    public var tiles: [ServiceTile] {
        services.map { service in
            ServiceTile(
                id: service.id, name: service.name,
                isSubscribed: !service.tmdbProviderIDs.isDisjoint(with: subscribedProviderIDs))
        }
    }

    /// Marks a service subscribed if it is not, and the reverse. Every plan
    /// of the service is added or removed together. Identifiers that belong
    /// to no tile are left as they are.
    public func toggle(_ serviceID: String) {
        guard let service = services.first(where: { $0.id == serviceID }) else { return }
        // Start from what is stored, so a change synced from another Apple
        // TV a moment ago is not undone.
        let current = (try? store.subscribedProviderIDs()) ?? subscribedProviderIDs
        let updated =
            current.isDisjoint(with: service.tmdbProviderIDs)
            ? current.union(service.tmdbProviderIDs)
            : current.subtracting(service.tmdbProviderIDs)
        do {
            try store.setSubscribedProviderIDs(updated)
            subscribedProviderIDs = updated
            errorMessage = nil
        } catch {
            errorMessage = "That change could not be saved. Try again."
        }
    }

    public func dismissError() {
        errorMessage = nil
    }

    // MARK: Sync

    /// Asks the system about the iCloud account.
    public func refreshSync() async {
        await syncStatus.refreshAccount()
    }

    /// The rows of the sync card.
    ///
    /// - Parameter titleCount: How many titles are on the list. The screen
    ///   counts them through its SwiftData query.
    public func syncRows(titleCount: Int) -> [SyncRow] {
        [
            SyncRow(label: "iCloud", value: accountText),
            SyncRow(label: "Last synced", value: lastSyncedText),
            SyncRow(label: "Titles on your list", value: String(max(titleCount, 0))),
        ]
    }

    private var accountText: String {
        switch syncStatus.accountState {
        case .checking: "Checking"
        case .available: "On"
        case .signedOut: "Signed out"
        case .restricted: "Restricted"
        case .unknown: "Unavailable"
        }
    }

    private var lastSyncedText: String {
        switch syncStatus.accountState {
        case .available: break
        case .checking: return "Checking"
        case .signedOut, .restricted, .unknown: return "Not syncing"
        }
        if syncStatus.lastAttemptFailed { return "Could not sync" }
        guard let date = syncStatus.lastSynced else { return "Not yet" }

        let seconds = now().timeIntervalSince(date)
        // A time in the future is a clock that has since been corrected.
        if seconds < 60 { return "Just now" }
        let minutes = Int(seconds / 60)
        if minutes < 60 { return minutes == 1 ? "1 minute ago" : "\(minutes) minutes ago" }
        let hours = minutes / 60
        if hours < 24 { return hours == 1 ? "1 hour ago" : "\(hours) hours ago" }
        let style = Date.FormatStyle(
            locale: locale, calendar: calendar, timeZone: calendar.timeZone
        )
        .month(.wide).day()
        return date.formatted(style)
    }
}
