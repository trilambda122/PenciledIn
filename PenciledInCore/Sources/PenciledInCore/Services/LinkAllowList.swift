import Foundation

/// The only way a link into a streaming app is made.
///
/// A link from a web service is never opened as received. It is taken apart,
/// each part is checked against what is known about the service it claims to
/// belong to, and a new URL is built from the checked parts.
public protocol LinkAllowList: Sendable {
    /// The known service with this Streaming Availability identifier.
    func service(id: String) -> StreamingService?

    /// The links for a title on a service. `nil` when the service is not
    /// known. When the service is known but the received link is missing or
    /// fails a check, the result has no title link and opens the app's home.
    func watchLink(serviceID: String, receivedLink: String?) -> WatchLink?

    /// The links that play a trailer on YouTube, built from a video
    /// identifier. `nil` when the identifier is not a plain YouTube one.
    func trailerLink(youTubeKey: String) -> WatchLink?

    /// Whether a URL is one this allow-list could have made. The launcher
    /// asks this again immediately before opening anything.
    func permits(_ url: URL) -> Bool
}

/// The allow-list the app uses: the major United States streaming services.
public struct StandardLinkAllowList: LinkAllowList {
    /// The longest received link that is looked at.
    static let maximumLinkLength = 500
    static let maximumPathLength = 300

    /// The known services. The home links are the apps' own URL schemes and
    /// must be confirmed on a real Apple TV: see `docs/API-NOTES.md`.
    ///
    /// Each service's TMDB provider numbers cover its own plans, such as
    /// Netflix and Netflix Standard with Ads, and were confirmed against
    /// TMDB's United States provider list on 2026-12-21. They leave out the
    /// same service resold as a channel inside another app, and stores that
    /// rent and sell.
    public static let services: [StreamingService] = [
        StreamingService(
            id: "netflix", name: "Netflix", tmdbProviderIDs: [8, 175, 1796],
            titlePaths: ["www.netflix.com": ["/title/", "/watch/"]],
            homeLink: "nflx://",
            // Seen on a real Apple TV with v1.0-b1: a title link opens
            // Netflix at its home screen, not at the title. Five link forms
            // were tried on 2026-12-27 and none opened a title.
            opensTitleLinks: false),
        StreamingService(
            id: "prime", name: "Prime Video", tmdbProviderIDs: [9, 2100],
            titlePaths: [
                // amazon.com is a shop; only its video pages are allowed.
                "www.amazon.com": ["/gp/video/"],
                "www.primevideo.com": ["/detail/", "/dp/"],
            ],
            homeLink: "aiv://"),
        StreamingService(
            id: "disney", name: "Disney+", tmdbProviderIDs: [337],
            titlePaths: ["www.disneyplus.com": []],
            homeLink: "disneyplus://"),
        StreamingService(
            id: "hbo", name: "HBO Max", tmdbProviderIDs: [1899],
            titlePaths: ["play.max.com": [], "play.hbomax.com": []],
            homeLink: "hbomax://"),
        StreamingService(
            id: "hulu", name: "Hulu", tmdbProviderIDs: [15],
            titlePaths: ["www.hulu.com": []],
            homeLink: "hulu://"),
        StreamingService(
            id: "apple", name: "Apple TV", tmdbProviderIDs: [350],
            titlePaths: ["tv.apple.com": []],
            homeLink: "https://tv.apple.com/"),
        StreamingService(
            id: "peacock", name: "Peacock", tmdbProviderIDs: [386, 387],
            titlePaths: ["www.peacocktv.com": []],
            homeLink: "peacock://"),
        StreamingService(
            id: "paramount", name: "Paramount+", tmdbProviderIDs: [531, 2303, 2616],
            titlePaths: ["www.paramountplus.com": []],
            homeLink: "pplus://"),
        StreamingService(
            id: "plutotv", name: "Pluto TV", tmdbProviderIDs: [300],
            titlePaths: ["pluto.tv": []],
            homeLink: "plutotv://"),
        StreamingService(
            id: "tubi", name: "Tubi", tmdbProviderIDs: [73],
            titlePaths: ["tubitv.com": []],
            homeLink: "tubitv://"),
    ]

    /// The services a household subscribes to, in the order Settings shows
    /// them. Pluto TV and Tubi are free, so there is nothing to choose.
    public static let subscriptionServices: [StreamingService] =
        ["netflix", "hbo", "hulu", "disney", "prime", "apple", "peacock", "paramount"]
        .compactMap { id in services.first { $0.id == id } }

    /// YouTube, for trailers only. It is not a place to watch a title, so it
    /// is not among `services`.
    static let youTube = StreamingService(
        id: "youtube", name: "YouTube", tmdbProviderIDs: [],
        titlePaths: [:], homeLink: "youtube://")
    /// The form the YouTube app plays on Apple TV, found by trying each
    /// candidate on a real one on 2026-12-27: see `docs/API-NOTES.md`. The
    /// web address `https://www.youtube.com/watch?v=` opened the app without
    /// the video when the system was asked to open it, so it is not used.
    private static let trailerPrefix = "youtube://watch/"

    private let servicesByID: [String: StreamingService]
    private let homeLinks: Set<String>

    public init() {
        self.init(services: Self.services)
    }

    init(services: [StreamingService]) {
        var byID: [String: StreamingService] = [:]
        for service in services where byID[service.id] == nil {
            byID[service.id] = service
        }
        servicesByID = byID
        homeLinks = Set(services.map(\.homeLink))
    }

    public func service(id: String) -> StreamingService? {
        servicesByID[id]
    }

    public func watchLink(serviceID: String, receivedLink: String?) -> WatchLink? {
        guard let service = service(id: serviceID), let homeURL = URL(string: service.homeLink)
        else { return nil }
        return WatchLink(
            service: service,
            titleURL: receivedLink.flatMap { Self.titleURL(from: $0, on: service) },
            homeURL: homeURL)
    }

    public func trailerLink(youTubeKey: String) -> WatchLink? {
        guard let key = ResponseSanitizer.youTubeKey(youTubeKey),
            let titleURL = URL(string: Self.trailerPrefix + key),
            let homeURL = URL(string: Self.youTube.homeLink)
        else { return nil }
        return WatchLink(service: Self.youTube, titleURL: titleURL, homeURL: homeURL)
    }

    public func permits(_ url: URL) -> Bool {
        let text = url.absoluteString
        if homeLinks.contains(text) || text == Self.youTube.homeLink { return true }
        if text.hasPrefix(Self.trailerPrefix) {
            // A trailer link is that prefix and a plain video identifier.
            return ResponseSanitizer.youTubeKey(String(text.dropFirst(Self.trailerPrefix.count)))
                != nil
        }
        // A title link is permitted only if checking it again, against some
        // known service, rebuilds exactly the same URL.
        return servicesByID.values.contains { Self.titleURL(from: text, on: $0) == url }
    }

    // MARK: Checking a received link

    /// The title link rebuilt from a received link, or `nil` if any part of
    /// the received link is not what the service's own links look like.
    static func titleURL(from received: String, on service: StreamingService) -> URL? {
        guard received.utf8.count <= maximumLinkLength,
            // Printable ASCII only: no spaces, control characters, or
            // look-alike letters from other alphabets.
            received.unicodeScalars.allSatisfy({ (0x21...0x7E).contains($0.value) }),
            !received.contains("\\"),
            let components = URLComponents(string: received),
            components.scheme?.lowercased() == "https",
            components.user == nil, components.password == nil, components.port == nil,
            let host = components.host?.lowercased(),
            // The host must be one of this service's own, matched exactly.
            let prefixes = service.titlePaths[host]
        else { return nil }

        // Letters, digits and a few marks, in segments separated by single
        // slashes. No percent escapes, so nothing can hide in an encoding.
        let path = components.percentEncodedPath
        guard path.utf8.count <= maximumPathLength,
            path.wholeMatch(of: /(\/[A-Za-z0-9._~-]+)+\/?/) != nil,
            !path.split(separator: "/").contains(where: { $0.allSatisfy { $0 == "." } }),
            prefixes.isEmpty || prefixes.contains(where: { path.hasPrefix($0) })
        else { return nil }

        // Built from the checked host and path alone. The query and fragment
        // of the received link are dropped.
        return URL(string: "https://\(host)\(path)")
    }
}
