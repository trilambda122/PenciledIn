import Foundation
import SwiftData
import Testing

@testable import PenciledInCore

@MainActor
@Suite("Watchlist store")
struct WatchlistStoreTests {
    // MARK: Create

    @Test("Adding a title stores every field and starts it unwatched")
    func addStoresFields() throws {
        let fixture = try StoreFixture()

        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: "/matrix.jpg")

        #expect(entry.tmdbID == 603)
        #expect(entry.mediaType == .movie)
        #expect(entry.mediaTypeRawValue == "movie")
        #expect(entry.title == "The Matrix")
        #expect(entry.posterPath == "/matrix.jpg")
        #expect(entry.dateAdded == fixture.clock.now)
        #expect(entry.isWatched == false)
        #expect(entry.dateWatched == nil)
        #expect(entry.listID == WatchlistEntry.defaultListID)
        #expect(try fixture.savedEntryCount() == 1)
    }

    @Test("A TV show is stored as one entry with the TV media type")
    func addTVShow() throws {
        let fixture = try StoreFixture()

        let entry = try fixture.store.add(
            tmdbID: 1396, mediaType: .tv, title: "Breaking Bad", posterPath: nil)

        #expect(entry.mediaType == .tv)
        #expect(entry.mediaTypeRawValue == "tv")
        #expect(entry.posterPath == nil)
    }

    @Test("The title is trimmed and an empty poster path is stored as none")
    func addNormalizesInput() throws {
        let fixture = try StoreFixture()

        let entry = try fixture.store.add(
            tmdbID: 11, mediaType: .movie, title: "  Star Wars \n", posterPath: "")

        #expect(entry.title == "Star Wars")
        #expect(entry.posterPath == nil)
    }

    @Test("A TMDB identifier that is not positive is rejected", arguments: [0, -1, Int.min])
    func addRejectsInvalidID(tmdbID: Int) throws {
        let fixture = try StoreFixture()

        #expect(throws: WatchlistStoreError.invalidTMDBID) {
            try fixture.store.add(
                tmdbID: tmdbID, mediaType: .movie, title: "Title", posterPath: nil)
        }
        #expect(try fixture.savedEntryCount() == 0)
    }

    @Test("An empty or whitespace title is rejected", arguments: ["", "   ", "\n\t"])
    func addRejectsEmptyTitle(title: String) throws {
        let fixture = try StoreFixture()

        #expect(throws: WatchlistStoreError.emptyTitle) {
            try fixture.store.add(tmdbID: 1, mediaType: .movie, title: title, posterPath: nil)
        }
        #expect(try fixture.savedEntryCount() == 0)
    }

    // MARK: Duplicate rejection

    @Test("The same title cannot be added twice")
    func addRejectsDuplicate() throws {
        let fixture = try StoreFixture()
        let first = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)

        #expect(throws: WatchlistStoreError.alreadyOnList) {
            try fixture.store.add(
                tmdbID: 603, mediaType: .movie, title: "The Matrix (again)", posterPath: "/new.jpg")
        }

        #expect(try fixture.savedEntryCount() == 1)
        #expect(first.title == "The Matrix")
        #expect(first.posterPath == nil)
    }

    @Test("A watched title still cannot be added again")
    func addRejectsDuplicateOfWatchedTitle() throws {
        let fixture = try StoreFixture()
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        try fixture.store.setWatched(true, for: entry)

        #expect(throws: WatchlistStoreError.alreadyOnList) {
            try fixture.store.add(
                tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        }
    }

    @Test("A movie and a TV show that share a TMDB number are different titles")
    func sameIDDifferentMediaTypeIsNotADuplicate() throws {
        let fixture = try StoreFixture()

        try fixture.store.add(tmdbID: 550, mediaType: .movie, title: "Fight Club", posterPath: nil)
        try fixture.store.add(tmdbID: 550, mediaType: .tv, title: "Some Show", posterPath: nil)

        #expect(try fixture.savedEntryCount() == 2)
        #expect(try fixture.store.entry(tmdbID: 550, mediaType: .movie)?.title == "Fight Club")
        #expect(try fixture.store.entry(tmdbID: 550, mediaType: .tv)?.title == "Some Show")
    }

    @Test("A removed title can be added again")
    func addAfterRemove() throws {
        let fixture = try StoreFixture()
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        try fixture.store.remove(entry)

        try fixture.store.add(tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)

        #expect(try fixture.savedEntryCount() == 1)
    }

    // MARK: Read

    @Test("An empty list reads as empty")
    func entriesWhenEmpty() throws {
        let fixture = try StoreFixture()

        #expect(try fixture.store.entries().isEmpty)
        #expect(try fixture.store.entry(tmdbID: 603, mediaType: .movie) == nil)
    }

    @Test("Entries are returned newest first")
    func entriesNewestFirst() throws {
        let fixture = try StoreFixture()
        try fixture.store.add(tmdbID: 1, mediaType: .movie, title: "First", posterPath: nil)
        fixture.clock.advance(by: 60)
        try fixture.store.add(tmdbID: 2, mediaType: .tv, title: "Second", posterPath: nil)
        fixture.clock.advance(by: 60)
        try fixture.store.add(tmdbID: 3, mediaType: .movie, title: "Third", posterPath: nil)

        #expect(try fixture.store.entries().map(\.title) == ["Third", "Second", "First"])
    }

    @Test("A title is found by its TMDB identifier and media type")
    func entryLookup() throws {
        let fixture = try StoreFixture()
        try fixture.store.add(tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)

        #expect(try fixture.store.entry(tmdbID: 603, mediaType: .movie)?.title == "The Matrix")
        #expect(try fixture.store.entry(tmdbID: 603, mediaType: .tv) == nil)
        #expect(try fixture.store.entry(tmdbID: 604, mediaType: .movie) == nil)
    }

    @Test("Each list holds its own entries")
    func listsAreSeparate() throws {
        let fixture = try StoreFixture()
        let otherStore = fixture.store(forList: "someone-else")
        try fixture.store.add(tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)

        // The same title on another list is not a duplicate.
        let other = try otherStore.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)

        #expect(other.listID == "someone-else")
        #expect(try fixture.store.entries().count == 1)
        #expect(try otherStore.entries().count == 1)
        #expect(try fixture.savedEntryCount() == 2)
    }

    // MARK: Update

    @Test("Marking a title watched records the date")
    func setWatchedRecordsDate() throws {
        let fixture = try StoreFixture()
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        fixture.clock.advance(by: 3_600)
        let watchedAt = fixture.clock.now

        try fixture.store.setWatched(true, for: entry)

        #expect(entry.isWatched)
        #expect(entry.dateWatched == watchedAt)
        #expect(entry.dateAdded == watchedAt.addingTimeInterval(-3_600))
    }

    @Test("Marking a watched title watched again keeps the original date")
    func setWatchedTwiceKeepsDate() throws {
        let fixture = try StoreFixture()
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        try fixture.store.setWatched(true, for: entry)
        let firstWatchedAt = entry.dateWatched
        fixture.clock.advance(by: 86_400)

        try fixture.store.setWatched(true, for: entry)

        #expect(entry.dateWatched == firstWatchedAt)
    }

    @Test("Marking a title unwatched clears the date and keeps it on the list")
    func setUnwatchedClearsDate() throws {
        let fixture = try StoreFixture()
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        try fixture.store.setWatched(true, for: entry)

        try fixture.store.setWatched(false, for: entry)

        #expect(entry.isWatched == false)
        #expect(entry.dateWatched == nil)
        #expect(try fixture.savedEntryCount() == 1)
    }

    @Test("Watching a title again after unwatching it records the new date")
    func rewatchRecordsNewDate() throws {
        let fixture = try StoreFixture()
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        try fixture.store.setWatched(true, for: entry)
        try fixture.store.setWatched(false, for: entry)
        fixture.clock.advance(by: 86_400)

        try fixture.store.setWatched(true, for: entry)

        #expect(entry.dateWatched == fixture.clock.now)
    }

    @Test("Marking one title watched leaves the others alone")
    func setWatchedAffectsOneEntry() throws {
        let fixture = try StoreFixture()
        let watched = try fixture.store.add(
            tmdbID: 1, mediaType: .movie, title: "Watched", posterPath: nil)
        let unwatched = try fixture.store.add(
            tmdbID: 2, mediaType: .movie, title: "Unwatched", posterPath: nil)

        try fixture.store.setWatched(true, for: watched)

        #expect(unwatched.isWatched == false)
        #expect(unwatched.dateWatched == nil)
    }

    @Test("A watched change is saved, not only held in memory")
    func setWatchedIsSaved() throws {
        let fixture = try StoreFixture()
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        try fixture.store.setWatched(true, for: entry)

        let saved = try ModelContext(fixture.container).fetch(FetchDescriptor<WatchlistEntry>())

        #expect(saved.count == 1)
        #expect(saved.first?.isWatched == true)
        #expect(saved.first?.dateWatched == fixture.clock.now)
    }

    // MARK: Delete

    @Test("Removing a title deletes it and leaves the others")
    func removeDeletesOneEntry() throws {
        let fixture = try StoreFixture()
        let removed = try fixture.store.add(
            tmdbID: 1, mediaType: .movie, title: "Removed", posterPath: nil)
        try fixture.store.add(tmdbID: 2, mediaType: .tv, title: "Kept", posterPath: nil)

        try fixture.store.remove(removed)

        #expect(try fixture.store.entries().map(\.title) == ["Kept"])
        #expect(try fixture.store.entry(tmdbID: 1, mediaType: .movie) == nil)
        #expect(try fixture.savedEntryCount() == 1)
    }

    @Test("A watched title can be removed")
    func removeWatchedEntry() throws {
        let fixture = try StoreFixture()
        let entry = try fixture.store.add(
            tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)
        try fixture.store.setWatched(true, for: entry)

        try fixture.store.remove(entry)

        #expect(try fixture.savedEntryCount() == 0)
    }

    // MARK: Duplicates from sync

    @Test("Cleanup on a list with no duplicates removes nothing")
    func cleanupWithoutDuplicates() throws {
        let fixture = try StoreFixture()
        try fixture.store.add(tmdbID: 1, mediaType: .movie, title: "One", posterPath: nil)
        try fixture.store.add(tmdbID: 2, mediaType: .tv, title: "Two", posterPath: nil)

        #expect(try fixture.store.removeDuplicateEntries() == 0)
        #expect(try fixture.savedEntryCount() == 2)
    }

    @Test("Cleanup on an empty list removes nothing")
    func cleanupOnEmptyList() throws {
        let fixture = try StoreFixture()

        #expect(try fixture.store.removeDuplicateEntries() == 0)
    }

    @Test("Cleanup keeps the oldest copy of a title and removes the rest")
    func cleanupKeepsOldest() throws {
        let fixture = try StoreFixture()
        try fixture.insertSyncedEntry(tmdbID: 603, title: "Newest", addedSecondsFromNow: -10)
        try fixture.insertSyncedEntry(tmdbID: 603, title: "Oldest", addedSecondsFromNow: -300)
        try fixture.insertSyncedEntry(tmdbID: 603, title: "Middle", addedSecondsFromNow: -100)

        #expect(try fixture.store.removeDuplicateEntries() == 2)

        #expect(try fixture.store.entries().map(\.title) == ["Oldest"])
        #expect(try fixture.savedEntryCount() == 1)
    }

    @Test("Cleanup keeps the entry that lookups were already returning")
    func cleanupKeepsTheEntryLookupReturns() throws {
        let fixture = try StoreFixture()
        try fixture.insertSyncedEntry(tmdbID: 603, addedSecondsFromNow: -10)
        try fixture.insertSyncedEntry(tmdbID: 603, addedSecondsFromNow: -300)
        let beforeCleanup = try #require(try fixture.store.entry(tmdbID: 603, mediaType: .movie))

        try fixture.store.removeDuplicateEntries()

        let afterCleanup = try #require(try fixture.store.entry(tmdbID: 603, mediaType: .movie))
        #expect(afterCleanup.persistentModelID == beforeCleanup.persistentModelID)
    }

    @Test("A watched mark on a removed copy carries over to the kept entry")
    func cleanupCarriesWatchedMark() throws {
        let fixture = try StoreFixture()
        try fixture.insertSyncedEntry(tmdbID: 603, addedSecondsFromNow: -300)
        try fixture.insertSyncedEntry(
            tmdbID: 603, addedSecondsFromNow: -100, watchedSecondsFromNow: -50)

        try fixture.store.removeDuplicateEntries()

        let entry = try #require(try fixture.store.entry(tmdbID: 603, mediaType: .movie))
        #expect(entry.isWatched)
        #expect(entry.dateWatched == fixture.clock.now.addingTimeInterval(-50))
        #expect(entry.dateAdded == fixture.clock.now.addingTimeInterval(-300))
    }

    @Test("When several copies were watched, the earliest watched date is kept")
    func cleanupKeepsEarliestWatchedDate() throws {
        let fixture = try StoreFixture()
        try fixture.insertSyncedEntry(
            tmdbID: 603, addedSecondsFromNow: -300, watchedSecondsFromNow: -20)
        try fixture.insertSyncedEntry(
            tmdbID: 603, addedSecondsFromNow: -100, watchedSecondsFromNow: -80)

        try fixture.store.removeDuplicateEntries()

        let entry = try #require(try fixture.store.entry(tmdbID: 603, mediaType: .movie))
        #expect(entry.dateWatched == fixture.clock.now.addingTimeInterval(-80))
    }

    @Test("A watched kept entry stays watched when its copy was not")
    func cleanupKeepsWatchedOriginal() throws {
        let fixture = try StoreFixture()
        try fixture.insertSyncedEntry(
            tmdbID: 603, addedSecondsFromNow: -300, watchedSecondsFromNow: -200)
        try fixture.insertSyncedEntry(tmdbID: 603, addedSecondsFromNow: -100)

        try fixture.store.removeDuplicateEntries()

        let entry = try #require(try fixture.store.entry(tmdbID: 603, mediaType: .movie))
        #expect(entry.isWatched)
        #expect(entry.dateWatched == fixture.clock.now.addingTimeInterval(-200))
    }

    @Test("The kept entry takes a poster from a copy when it has none")
    func cleanupFillsMissingPoster() throws {
        let fixture = try StoreFixture()
        try fixture.insertSyncedEntry(tmdbID: 603, addedSecondsFromNow: -300)
        try fixture.insertSyncedEntry(
            tmdbID: 603, posterPath: "/matrix.jpg", addedSecondsFromNow: -100)

        try fixture.store.removeDuplicateEntries()

        #expect(
            try fixture.store.entry(tmdbID: 603, mediaType: .movie)?.posterPath == "/matrix.jpg")
    }

    @Test("Cleanup treats a movie and a TV show with the same number as different titles")
    func cleanupRespectsMediaType() throws {
        let fixture = try StoreFixture()
        try fixture.insertSyncedEntry(tmdbID: 550, mediaType: .movie, addedSecondsFromNow: -300)
        try fixture.insertSyncedEntry(tmdbID: 550, mediaType: .tv, addedSecondsFromNow: -100)

        #expect(try fixture.store.removeDuplicateEntries() == 0)
        #expect(try fixture.savedEntryCount() == 2)
    }

    @Test("Cleanup leaves other lists alone")
    func cleanupRespectsLists() throws {
        let fixture = try StoreFixture()
        try fixture.insertSyncedEntry(tmdbID: 603, addedSecondsFromNow: -300)
        try fixture.insertSyncedEntry(
            tmdbID: 603, addedSecondsFromNow: -200, listID: "someone-else")
        try fixture.insertSyncedEntry(
            tmdbID: 603, addedSecondsFromNow: -100, listID: "someone-else")

        // The household list has one copy; the other list's pair is not its concern.
        #expect(try fixture.store.removeDuplicateEntries() == 0)
        #expect(try fixture.savedEntryCount() == 3)

        #expect(try fixture.store(forList: "someone-else").removeDuplicateEntries() == 1)
        #expect(try fixture.savedEntryCount() == 2)
    }

    @Test("Cleanup handles several duplicated titles at once and is safe to repeat")
    func cleanupMultipleTitlesAndRepeat() throws {
        let fixture = try StoreFixture()
        try fixture.insertSyncedEntry(tmdbID: 1, title: "One", addedSecondsFromNow: -500)
        try fixture.insertSyncedEntry(tmdbID: 1, title: "One", addedSecondsFromNow: -400)
        try fixture.insertSyncedEntry(tmdbID: 2, title: "Two", addedSecondsFromNow: -300)
        try fixture.insertSyncedEntry(tmdbID: 2, title: "Two", addedSecondsFromNow: -200)
        try fixture.insertSyncedEntry(tmdbID: 3, title: "Three", addedSecondsFromNow: -100)

        #expect(try fixture.store.removeDuplicateEntries() == 2)
        #expect(try fixture.store.removeDuplicateEntries() == 0)

        #expect(try fixture.store.entries().map(\.title) == ["Three", "Two", "One"])
        #expect(try fixture.savedEntryCount() == 3)
    }

    // MARK: My services

    @Test("No services are selected at first")
    func servicesStartEmpty() throws {
        let fixture = try StoreFixture()

        #expect(try fixture.store.subscribedProviderIDs().isEmpty)
    }

    @Test("The service selection is saved and can be replaced")
    func servicesSetAndReplace() throws {
        let fixture = try StoreFixture()

        try fixture.store.setSubscribedProviderIDs([8, 1899])
        #expect(try fixture.store.subscribedProviderIDs() == [8, 1899])

        try fixture.store.setSubscribedProviderIDs([15])
        #expect(try fixture.store.subscribedProviderIDs() == [15])

        try fixture.store.setSubscribedProviderIDs([])
        #expect(try fixture.store.subscribedProviderIDs().isEmpty)

        let records = try ModelContext(fixture.container).fetch(
            FetchDescriptor<ServiceSelection>())
        #expect(records.count == 1)
    }

    @Test("Extra selection records from a sync race collapse to the newest")
    func servicesMergeDuplicateRecords() throws {
        let fixture = try StoreFixture()
        let context = fixture.container.mainContext
        let older = fixture.clock.now.addingTimeInterval(-600)
        let newer = fixture.clock.now.addingTimeInterval(-60)
        context.insert(ServiceSelection(tmdbProviderIDs: [2], dateModified: older))
        context.insert(ServiceSelection(tmdbProviderIDs: [8], dateModified: newer))
        try context.save()

        // Reading uses the most recently modified record.
        #expect(try fixture.store.subscribedProviderIDs() == [8])

        // Writing leaves exactly one record.
        try fixture.store.setSubscribedProviderIDs([337])
        let records = try ModelContext(fixture.container).fetch(
            FetchDescriptor<ServiceSelection>())
        #expect(records.count == 1)
        #expect(records.first?.tmdbProviderIDs == [337])
        #expect(records.first?.dateModified == fixture.clock.now)
    }

    @Test("Changing services does not touch the watchlist")
    func servicesAreIndependentOfEntries() throws {
        let fixture = try StoreFixture()
        try fixture.store.add(tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)

        try fixture.store.setSubscribedProviderIDs([8])

        #expect(try fixture.savedEntryCount() == 1)
    }
}
