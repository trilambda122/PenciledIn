import Foundation
import SwiftData

/// The watchlist store backed by SwiftData.
///
/// It works on the main actor so it can share the model container's main
/// context with the views. A write is then visible to a screen's query at
/// once, without waiting for a merge from another context.
@MainActor
public final class SwiftDataWatchlistStore: WatchlistStore {
    private let modelContext: ModelContext
    private let listID: String
    private let now: @MainActor () -> Date

    /// - Parameters:
    ///   - modelContext: The context to read and write. Pass the container's
    ///     `mainContext` in the app. The caller must keep the model container
    ///     alive for as long as the store is used; the context does not.
    ///   - listID: The list this store manages.
    ///   - now: The clock. Tests replace it to control recorded dates.
    public init(
        modelContext: ModelContext,
        listID: String = WatchlistEntry.defaultListID,
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.modelContext = modelContext
        self.listID = listID
        self.now = now
    }

    // MARK: Entries

    @discardableResult
    public func add(tmdbID: Int, mediaType: MediaType, title: String, posterPath: String?) throws
        -> WatchlistEntry
    {
        guard tmdbID > 0 else { throw WatchlistStoreError.invalidTMDBID }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { throw WatchlistStoreError.emptyTitle }
        guard try entry(tmdbID: tmdbID, mediaType: mediaType) == nil else {
            throw WatchlistStoreError.alreadyOnList
        }

        let entry = WatchlistEntry(
            tmdbID: tmdbID,
            mediaType: mediaType,
            title: trimmedTitle,
            posterPath: posterPath.flatMap { $0.isEmpty ? nil : $0 },
            dateAdded: now(),
            listID: listID
        )
        modelContext.insert(entry)
        try save()
        return entry
    }

    public func entries() throws -> [WatchlistEntry] {
        let listID = listID
        let descriptor = FetchDescriptor<WatchlistEntry>(
            predicate: #Predicate { $0.listID == listID },
            sortBy: [SortDescriptor(\.dateAdded, order: .reverse)]
        )
        return try modelContext.fetch(descriptor)
    }

    public func entry(tmdbID: Int, mediaType: MediaType) throws -> WatchlistEntry? {
        let listID = listID
        let mediaTypeRawValue = mediaType.rawValue
        var descriptor = FetchDescriptor<WatchlistEntry>(
            predicate: #Predicate {
                $0.tmdbID == tmdbID
                    && $0.mediaTypeRawValue == mediaTypeRawValue
                    && $0.listID == listID
            },
            // If iCloud ever delivers two copies of a title, always act on
            // the older one so every Apple TV picks the same record.
            sortBy: [SortDescriptor(\.dateAdded)]
        )
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    public func setWatched(_ isWatched: Bool, for entry: WatchlistEntry) throws {
        guard entry.isWatched != isWatched else { return }
        entry.isWatched = isWatched
        entry.dateWatched = isWatched ? now() : nil
        try save()
    }

    public func remove(_ entry: WatchlistEntry) throws {
        modelContext.delete(entry)
        try save()
    }

    @discardableResult
    public func removeDuplicateEntries() throws -> Int {
        /// What identifies a title within this list.
        struct TitleKey: Hashable {
            let tmdbID: Int
            let mediaTypeRawValue: String
        }

        let listID = listID
        // Oldest first, so the first entry seen for a title is the one to keep.
        // This matches `entry(tmdbID:mediaType:)`, which also picks the oldest.
        let descriptor = FetchDescriptor<WatchlistEntry>(
            predicate: #Predicate { $0.listID == listID },
            sortBy: [SortDescriptor(\.dateAdded)]
        )

        var kept: [TitleKey: WatchlistEntry] = [:]
        var removedCount = 0
        for entry in try modelContext.fetch(descriptor) {
            let key = TitleKey(tmdbID: entry.tmdbID, mediaTypeRawValue: entry.mediaTypeRawValue)
            guard let original = kept[key] else {
                kept[key] = entry
                continue
            }

            // Carry a watched mark over to the entry that stays.
            if entry.isWatched {
                let dates = [original.dateWatched, entry.dateWatched].compactMap { $0 }
                original.isWatched = true
                original.dateWatched = dates.min()
            }
            if original.posterPath == nil {
                original.posterPath = entry.posterPath
            }
            modelContext.delete(entry)
            removedCount += 1
        }

        if removedCount > 0 {
            try save()
        }
        return removedCount
    }

    // MARK: My services

    public func subscribedProviderIDs() throws -> Set<Int> {
        Set(try serviceSelections().first?.tmdbProviderIDs ?? [])
    }

    public func setSubscribedProviderIDs(_ providerIDs: Set<Int>) throws {
        let selections = try serviceSelections()
        let sortedIDs = providerIDs.sorted()

        if let current = selections.first {
            current.tmdbProviderIDs = sortedIDs
            current.dateModified = now()
            // Remove any extra records left by two devices saving a first
            // selection while offline.
            for extra in selections.dropFirst() {
                modelContext.delete(extra)
            }
        } else {
            modelContext.insert(ServiceSelection(tmdbProviderIDs: sortedIDs, dateModified: now()))
        }
        try save()
    }

    /// Every selection record, most recently modified first.
    private func serviceSelections() throws -> [ServiceSelection] {
        let descriptor = FetchDescriptor<ServiceSelection>(
            sortBy: [SortDescriptor(\.dateModified, order: .reverse)]
        )
        return try modelContext.fetch(descriptor)
    }

    // MARK: Saving

    /// Saves, and on failure discards the pending change so the context never
    /// shows the viewer something that was not stored.
    private func save() throws {
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
    }
}
