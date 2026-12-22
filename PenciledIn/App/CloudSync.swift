import CloudKit
import CoreData
import PenciledInCore

/// Asks CloudKit whether this Apple TV is signed in to iCloud.
nonisolated struct CloudKitAccountChecker: CloudAccountChecker {
    func accountState() async -> CloudAccountState {
        let container = CKContainer(identifier: PenciledInSchema.cloudKitContainerID)
        guard let status = try? await container.accountStatus() else { return .unknown }
        switch status {
        case .available: return .available
        case .noAccount: return .signedOut
        case .restricted: return .restricted
        case .couldNotDetermine, .temporarilyUnavailable: return .unknown
        @unknown default: return .unknown
        }
    }
}

/// Listens for the store's exchanges with iCloud and records when each one
/// finishes, so Settings can say when the watchlist last synced.
///
/// SwiftData syncs through Core Data's CloudKit support, which announces
/// every import and export it completes.
@MainActor
final class CloudSyncObserver {
    /// The registration. The observer lives as long as the app does, so it
    /// is never removed.
    private var token: (any NSObjectProtocol)?

    init(recordingTo status: SyncStatus) {
        token = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil,
            queue: .main
        ) { notification in
            let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            guard let event = notification.userInfo?[key] as? NSPersistentCloudKitContainer.Event,
                // Setup is not an exchange of data, and an event with no end
                // date is still running.
                event.type != .setup, let finished = event.endDate
            else { return }
            let succeeded = event.succeeded
            // Delivered on the main queue, as asked for above.
            MainActor.assumeIsolated {
                status.recordSync(finishedAt: finished, succeeded: succeeded)
            }
        }
    }
}
