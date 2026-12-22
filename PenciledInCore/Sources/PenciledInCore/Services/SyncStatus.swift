import Foundation
import Observation

/// Whether this Apple TV can sync through iCloud.
public enum CloudAccountState: Equatable, Sendable {
    /// Not asked yet.
    case checking
    /// Signed in, with iCloud available to the app.
    case available
    /// No Apple Account is signed in to iCloud on this Apple TV.
    case signedOut
    /// iCloud is restricted on this Apple TV, for example by parental
    /// controls.
    case restricted
    /// The state could not be determined.
    case unknown
}

/// Asks the system about the iCloud account. The app implements this with
/// CloudKit; tests substitute a fixed answer.
public protocol CloudAccountChecker: Sendable {
    func accountState() async -> CloudAccountState
}

/// A checker that always gives the same answer, for tests, previews, and
/// runs that keep their data out of iCloud.
public struct FixedCloudAccountChecker: CloudAccountChecker {
    private let state: CloudAccountState

    public init(_ state: CloudAccountState) {
        self.state = state
    }

    public func accountState() async -> CloudAccountState { state }
}

/// What the app knows about syncing: the iCloud account, and when the last
/// exchange with iCloud finished. Settings shows it.
@MainActor
@Observable
public final class SyncStatus {
    public private(set) var accountState: CloudAccountState = .checking
    /// When the most recent successful exchange with iCloud finished.
    public private(set) var lastSynced: Date?
    /// Whether the most recent exchange failed.
    public private(set) var lastAttemptFailed = false

    private let checker: any CloudAccountChecker

    public init(checker: any CloudAccountChecker) {
        self.checker = checker
    }

    /// Asks the system about the iCloud account again.
    public func refreshAccount() async {
        accountState = await checker.accountState()
    }

    /// Records that an exchange with iCloud finished. An older exchange
    /// reported late does not replace a newer one.
    public func recordSync(finishedAt date: Date, succeeded: Bool) {
        if succeeded {
            if lastSynced.map({ date > $0 }) ?? true {
                lastSynced = date
            }
            lastAttemptFailed = false
        } else {
            lastAttemptFailed = true
        }
    }
}
