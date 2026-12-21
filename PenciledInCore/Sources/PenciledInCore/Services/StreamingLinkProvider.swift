import Foundation

/// Why streaming links could not be fetched. None carries text from the web
/// service.
public enum StreamingLinkError: Error, Equatable, Sendable {
    /// The service could not be reached, timed out, reported a failure, or
    /// the month's requests are used up.
    case unavailable
    /// The service rejected the API key.
    case unauthorized
    /// The response was not what the service documents. It was discarded.
    case malformedResponse
}

/// The source of links that open a title inside a streaming app. Every link
/// it returns has passed the `LinkAllowList`.
public protocol StreamingLinkProvider: Sendable {
    /// The ways to watch a title in the United States, on the services the
    /// app knows. A title the service does not know has none, which is an
    /// empty list, not an error.
    func options(tmdbID: Int, mediaType: MediaType) async throws -> [StreamingOption]
}

/// The provider used when the app has no key. The Detail screen then offers
/// no "Watch on" button; everything else works.
public struct UnconfiguredStreamingLinkProvider: StreamingLinkProvider {
    public init() {}

    public func options(tmdbID: Int, mediaType: MediaType) async throws -> [StreamingOption] {
        throw StreamingLinkError.unauthorized
    }
}

/// Chooses which way to watch goes on the main "Watch on" button.
public enum StreamingOptionChooser {
    /// The best option for this household: something included with a service
    /// they have, then anything included with a subscription or free, then
    /// the first paid option. `nil` when there are no options.
    public static func primary(
        from options: [StreamingOption], subscribedProviderIDs: Set<Int>
    ) -> StreamingOption? {
        let included = options.filter(\.access.isIncluded)
        if let mine = included.first(where: {
            !$0.service.tmdbProviderIDs.isDisjoint(with: subscribedProviderIDs)
        }) {
            return mine
        }
        return included.first ?? options.first
    }
}

/// Keeps a title's streaming options for the rest of the session, so opening
/// its Detail screen again costs no request. The free plan allows about a
/// thousand requests a month.
public actor CachedStreamingLinkProvider: StreamingLinkProvider {
    /// How long fetched options are used before they are fetched again.
    public static let lifetime: TimeInterval = 24 * 60 * 60
    /// The most titles kept. The oldest are dropped first.
    public static let capacity = 200

    private let provider: any StreamingLinkProvider
    private let now: @Sendable () -> Date
    private var cache: [String: (options: [StreamingOption], fetchedAt: Date)] = [:]
    private var inFlight: [String: Task<[StreamingOption], any Error>] = [:]

    public init(
        provider: any StreamingLinkProvider,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.provider = provider
        self.now = now
    }

    public func options(tmdbID: Int, mediaType: MediaType) async throws -> [StreamingOption] {
        let key = "\(mediaType.rawValue)/\(tmdbID)"
        if let cached = cache[key] {
            let age = now().timeIntervalSince(cached.fetchedAt)
            if age >= 0, age < Self.lifetime { return cached.options }
        }
        if let running = inFlight[key] {
            return try await running.value
        }
        let provider = provider
        let task = Task { try await provider.options(tmdbID: tmdbID, mediaType: mediaType) }
        inFlight[key] = task
        defer { inFlight[key] = nil }

        // A failure is not cached, so the next visit tries again.
        let options = try await task.value
        cache[key] = (options, now())
        if cache.count > Self.capacity,
            let oldest = cache.min(by: { $0.value.fetchedAt < $1.value.fetchedAt })
        {
            cache[oldest.key] = nil
        }
        return options
    }
}
