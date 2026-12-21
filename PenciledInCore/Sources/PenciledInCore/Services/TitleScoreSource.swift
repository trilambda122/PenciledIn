import Foundation
import Synchronization

/// Where the screens get a title's scores. Unlike `ScoreProvider`, it is
/// asked by TMDB identifier and it never throws: scores are an extra, and a
/// poster without them is still a poster.
public protocol TitleScoreSource: Sendable {
    /// The scores for a title. `nil` when they could not be fetched;
    /// `Scores.none` when the title has none.
    func scores(tmdbID: Int, mediaType: MediaType) async -> Scores?
}

/// A source with no scores, for tests and previews that do not need them.
public struct NoScoreSource: TitleScoreSource {
    public init() {}

    public func scores(tmdbID: Int, mediaType: MediaType) async -> Scores? { nil }
}

/// Where the score cache is kept between launches.
public protocol ScoreCacheStorage: Sendable {
    /// The saved cache, or `nil` when there is none or it cannot be read.
    func load() -> Data?
    /// Saves the cache. A failure is ignored: the cache is rebuilt as needed.
    func save(_ data: Data)
}

/// The score cache as a file in the app's Caches directory. The system may
/// delete it when storage is short, which only costs a few requests. It holds
/// scores and public identifiers, and nothing secret.
public struct FileScoreCacheStorage: ScoreCacheStorage {
    /// A larger file than the cache could have written is not read.
    private static let maximumBytes = 1_000_000

    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// The cache file in the Caches directory.
    public init() {
        self.init(fileURL: URL.cachesDirectory.appending(path: "scores.json"))
    }

    public func load() -> Data? {
        guard let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey]),
            let size = values.fileSize, size <= Self.maximumBytes
        else { return nil }
        return try? Data(contentsOf: fileURL)
    }

    public func save(_ data: Data) {
        try? data.write(to: fileURL, options: .atomic)
    }
}

/// A score cache kept in memory, for tests and previews.
public final class InMemoryScoreCacheStorage: ScoreCacheStorage {
    private let data: Mutex<Data?>

    public init(_ data: Data? = nil) {
        self.data = Mutex(data)
    }

    public func load() -> Data? { data.withLock { $0 } }
    public func save(_ data: Data) { self.data.withLock { $0 = data } }
}

/// Scores from OMDb, cached so the free daily quota lasts.
///
/// A title's scores are kept for a day, in memory and on disk. Looking a
/// title up takes two requests the first time: TMDB for its IMDb identifier,
/// which is kept for good, then OMDb for the scores. A count of the day's
/// OMDb requests stops the app short of the quota; past it, only cached
/// scores are returned until the next day.
public actor CachedScoreSource: TitleScoreSource {
    /// How long fetched scores are used before they are fetched again.
    public static let lifetime: TimeInterval = 24 * 60 * 60
    /// The most OMDb requests made in one day. The free tier allows 1,000.
    public static let dailyBudget = 900
    /// The most titles kept. The oldest are dropped first.
    public static let capacity = 500

    struct Entry: Codable, Equatable {
        var imdbID: String?
        var scores: Scores?
        var fetchedAt: Date?
    }

    struct Saved: Codable {
        var entries: [String: Entry] = [:]
        /// The day `requests` counts, as `2026-12-21` in UTC.
        var day = ""
        var requests = 0
    }

    private let catalog: any TitleCatalog
    private let provider: any ScoreProvider
    private let storage: any ScoreCacheStorage
    private let now: @Sendable () -> Date

    private var saved: Saved?
    private var inFlight: [String: Task<Scores?, Never>] = [:]

    public init(
        catalog: any TitleCatalog,
        provider: any ScoreProvider,
        storage: any ScoreCacheStorage,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.catalog = catalog
        self.provider = provider
        self.storage = storage
        self.now = now
    }

    public func scores(tmdbID: Int, mediaType: MediaType) async -> Scores? {
        guard tmdbID > 0 else { return nil }
        let key = "\(mediaType.rawValue)/\(tmdbID)"

        if let entry = cache.entries[key], let scores = entry.scores, isFresh(entry) {
            return scores
        }
        // Two posters asking for one title share one fetch.
        if let running = inFlight[key] {
            return await running.value
        }
        let task = Task { await self.fetch(key: key, tmdbID: tmdbID, mediaType: mediaType) }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil
        return result
    }

    /// Fetches and caches. On any failure the last known scores are returned,
    /// however old, or `nil` when there are none.
    private func fetch(key: String, tmdbID: Int, mediaType: MediaType) async -> Scores? {
        let lastKnown = cache.entries[key]?.scores

        let imdbID: String
        if let known = cache.entries[key]?.imdbID {
            imdbID = known
        } else {
            let found: String?
            do {
                found = try await catalog.imdbID(tmdbID: tmdbID, mediaType: mediaType)
            } catch {
                // The lookup failed. Nothing is recorded, so it is tried again.
                return lastKnown
            }
            guard let found else {
                // TMDB has no IMDb page for the title, so OMDb cannot know it.
                // Look again in a day; an upcoming title gains one later.
                store(Entry(imdbID: nil, scores: Scores.none, fetchedAt: now()), for: key)
                return Scores.none
            }
            imdbID = found
        }
        guard spendRequest() else { return lastKnown }

        guard let scores = try? await provider.scores(imdbID: imdbID) else {
            // Keep the identifier, so the next try costs one request, not two.
            var entry = cache.entries[key] ?? Entry()
            entry.imdbID = imdbID
            store(entry, for: key)
            return lastKnown
        }
        store(Entry(imdbID: imdbID, scores: scores, fetchedAt: now()), for: key)
        return scores
    }

    private func isFresh(_ entry: Entry) -> Bool {
        guard let fetchedAt = entry.fetchedAt else { return false }
        let age = now().timeIntervalSince(fetchedAt)
        // A date in the future is a wrong clock or a damaged file.
        return age >= 0 && age < Self.lifetime
    }

    // MARK: The daily budget

    /// Counts one OMDb request against today. `false` when today's budget is
    /// spent, in which case no request may be made.
    private func spendRequest() -> Bool {
        let today = Self.day(of: now())
        var cache = cache
        if cache.day != today {
            cache.day = today
            cache.requests = 0
        }
        guard cache.requests < Self.dailyBudget else { return false }
        cache.requests += 1
        saved = cache
        return true
    }

    private static func day(of date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // MARK: Storage

    /// The cache, read from storage the first time it is needed.
    private var cache: Saved {
        if let saved { return saved }
        let loaded = Self.validated(
            storage.load().flatMap { try? JSONDecoder().decode(Saved.self, from: $0) })
        saved = loaded
        return loaded
    }

    private func store(_ entry: Entry, for key: String) {
        var cache = cache
        cache.entries[key] = entry
        if cache.entries.count > Self.capacity {
            let oldestFirst = cache.entries.sorted {
                ($0.value.fetchedAt ?? .distantPast) < ($1.value.fetchedAt ?? .distantPast)
            }
            for (key, _) in oldestFirst.prefix(cache.entries.count - Self.capacity) {
                cache.entries[key] = nil
            }
        }
        saved = cache
        if let data = try? JSONEncoder().encode(cache) {
            storage.save(data)
        }
    }

    /// Cleans a cache read from disk, which may have been damaged or edited:
    /// only well-formed keys and identifiers are kept. `Scores` drops any
    /// score outside its range as it decodes.
    private static func validated(_ loaded: Saved?) -> Saved {
        guard var loaded else { return Saved() }
        loaded.requests = max(0, loaded.requests)
        var entries: [String: Entry] = [:]
        for (key, entry) in loaded.entries {
            guard key.wholeMatch(of: /(movie|tv)\/[1-9][0-9]{0,11}/) != nil,
                entries.count < capacity
            else { continue }
            var entry = entry
            entry.imdbID = ResponseSanitizer.imdbID(entry.imdbID)
            entries[key] = entry
        }
        loaded.entries = entries
        return loaded
    }
}
