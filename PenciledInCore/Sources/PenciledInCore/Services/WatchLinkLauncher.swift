import Foundation

/// Opens a URL in another app. The app implements this with the system; tests
/// substitute a fake.
@MainActor
public protocol LinkOpener {
    /// Asks the system to open the URL. `false` when nothing could open it.
    func open(_ url: URL) async -> Bool
}

/// What happened when a title was sent to a streaming app.
public enum WatchLinkOutcome: Equatable, Sendable {
    /// The streaming app opened at the title.
    case openedTitle
    /// The title link could not be opened, so the app opened at its home.
    case openedApp
    /// Nothing could be opened. The app is probably not installed.
    case failed
}

/// Sends a title to a streaming app: the title link first, and the app's
/// home if the system cannot open that.
///
/// Each URL is checked against the allow-list again immediately before it is
/// opened, so nothing reaches the system that the allow-list would not make.
@MainActor
public struct WatchLinkLauncher {
    private let allowList: any LinkAllowList
    private let opener: any LinkOpener

    public init(allowList: any LinkAllowList = StandardLinkAllowList(), opener: any LinkOpener) {
        self.allowList = allowList
        self.opener = opener
    }

    public func open(_ link: WatchLink) async -> WatchLinkOutcome {
        if let titleURL = link.titleURL, await openIfPermitted(titleURL) {
            return .openedTitle
        }
        if await openIfPermitted(link.homeURL) {
            return .openedApp
        }
        return .failed
    }

    private func openIfPermitted(_ url: URL) async -> Bool {
        guard allowList.permits(url) else { return false }
        return await opener.open(url)
    }

    /// The message for an outcome the viewer should hear about, or `nil`
    /// when the title opened as asked.
    public static func message(for outcome: WatchLinkOutcome, service: StreamingService)
        -> String?
    {
        switch outcome {
        case .openedTitle: nil
        case .openedApp: nil
        case .failed: "\(service.name) could not be opened. Check that its app is installed."
        }
    }
}
