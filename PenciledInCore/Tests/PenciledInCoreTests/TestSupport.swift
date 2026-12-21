import Foundation
import SwiftData

@testable import PenciledInCore

/// A clock the test controls, so recorded dates can be asserted exactly.
@MainActor
final class TestClock {
    var now: Date

    init(_ now: Date = Date(timeIntervalSince1970: 1_800_000_000)) {
        self.now = now
    }

    func advance(by seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
    }
}

/// An in-memory container with CloudKit off, a store on its main context, and
/// the clock that store reads.
@MainActor
struct StoreFixture {
    let container: ModelContainer
    let clock: TestClock
    let store: SwiftDataWatchlistStore

    init() throws {
        let container = try PenciledInSchema.makeContainer(storage: .inMemory)
        let clock = TestClock()
        self.container = container
        self.clock = clock
        self.store = SwiftDataWatchlistStore(modelContext: container.mainContext) { clock.now }
    }

    /// A store for another list on the same container.
    func store(forList listID: String) -> SwiftDataWatchlistStore {
        let clock = clock
        return SwiftDataWatchlistStore(modelContext: container.mainContext, listID: listID) {
            clock.now
        }
    }

    /// Inserts an entry directly, bypassing the store's duplicate check, the
    /// way a second Apple TV's entry arrives through iCloud.
    @discardableResult
    func insertSyncedEntry(
        tmdbID: Int,
        mediaType: MediaType = .movie,
        title: String = "The Matrix",
        posterPath: String? = nil,
        addedSecondsFromNow: TimeInterval,
        watchedSecondsFromNow: TimeInterval? = nil,
        listID: String = WatchlistEntry.defaultListID
    ) throws -> WatchlistEntry {
        let entry = WatchlistEntry(
            tmdbID: tmdbID,
            mediaType: mediaType,
            title: title,
            posterPath: posterPath,
            dateAdded: clock.now.addingTimeInterval(addedSecondsFromNow),
            listID: listID
        )
        if let watchedSecondsFromNow {
            entry.isWatched = true
            entry.dateWatched = clock.now.addingTimeInterval(watchedSecondsFromNow)
        }
        container.mainContext.insert(entry)
        try container.mainContext.save()
        return entry
    }

    /// The number of entries stored in every list, read through a fresh
    /// context so only saved data is counted.
    func savedEntryCount() throws -> Int {
        try ModelContext(container).fetchCount(FetchDescriptor<WatchlistEntry>())
    }
}
