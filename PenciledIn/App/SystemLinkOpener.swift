import PenciledInCore
import UIKit

/// Hands a link to tvOS to open in another app.
///
/// It is only ever given URLs by `WatchLinkLauncher`, which checks each one
/// against the link allow-list first.
struct SystemLinkOpener: LinkOpener {
    func open(_ url: URL) async -> Bool {
        await UIApplication.shared.open(url)
    }
}
