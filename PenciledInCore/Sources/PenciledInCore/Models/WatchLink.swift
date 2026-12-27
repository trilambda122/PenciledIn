import Foundation

/// A streaming service the app knows how to open.
///
/// The known services are the allow-list: see `StandardLinkAllowList`. A
/// service that is not there cannot be opened, whatever a web service says.
public struct StreamingService: Hashable, Sendable, Identifiable {
    /// The service's identifier in the Streaming Availability API, such as
    /// `netflix`.
    public let id: String
    /// The name on the "Watch on" or "Go to" button.
    public let name: String
    /// The service's TMDB watch-provider identifiers, which is how the
    /// household's "my services" selection refers to it.
    public let tmdbProviderIDs: Set<Int>

    /// The web hosts a title link may point to, matched exactly, each with
    /// the beginnings a title link's path may have there. An empty list
    /// allows any path on that host.
    let titlePaths: [String: [String]]
    /// The link that opens the service's app at its home screen.
    let homeLink: String
    /// Whether the service's Apple TV app opens at a title when given the
    /// title's link. `false` for an app that is known to ignore title links
    /// and open at its home screen, so the button does not promise more
    /// than it does.
    let opensTitleLinks: Bool

    init(
        id: String,
        name: String,
        tmdbProviderIDs: Set<Int>,
        titlePaths: [String: [String]],
        homeLink: String,
        opensTitleLinks: Bool = true
    ) {
        self.id = id
        self.name = name
        self.tmdbProviderIDs = tmdbProviderIDs
        self.titlePaths = titlePaths
        self.homeLink = homeLink
        self.opensTitleLinks = opensTitleLinks
    }
}

/// How a title is offered on a service.
public enum StreamingAccess: String, Sendable, CaseIterable, Codable {
    case subscription
    case free
    case addon
    case rent
    case buy

    /// Whether watching costs nothing beyond a subscription the household
    /// may already have.
    public var isIncluded: Bool { self == .subscription || self == .free }
}

/// The links that open one title on one service: the title itself when the
/// service gave a usable link, and always the service's app as a fallback.
///
/// Only the allow-list can make one. Its memberwise initializer is internal
/// to the package, so a URL
/// received from a web service cannot be wrapped in a `WatchLink` and opened
/// without passing the allow-list first.
public struct WatchLink: Hashable, Sendable {
    public let service: StreamingService
    /// The title's page on the service, rebuilt from checked parts. `nil`
    /// when the service gave no link or one that failed the allow-list.
    public let titleURL: URL?
    /// The service's app at its home screen.
    public let homeURL: URL

    /// Whether opening this link is expected to land on the title itself.
    /// `false` when there is no title link, or when the service's app is
    /// known to ignore one; the app then opens at its home screen.
    public var opensTitle: Bool {
        titleURL != nil && service.opensTitleLinks
    }
}

/// One way to watch a title: a service, how it is offered there, and the
/// links that open it.
public struct StreamingOption: Hashable, Sendable {
    public let access: StreamingAccess
    public let link: WatchLink

    public var service: StreamingService { link.service }

    public init(access: StreamingAccess, link: WatchLink) {
        self.access = access
        self.link = link
    }
}
