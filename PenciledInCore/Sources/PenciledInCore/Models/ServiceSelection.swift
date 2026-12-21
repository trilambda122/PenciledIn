import Foundation
import SwiftData

/// The household's "my services" selection: the streaming services it
/// subscribes to.
///
/// The app keeps one record. CloudKit cannot enforce that, so two Apple TVs
/// that each save a first selection while offline can leave two records.
/// `WatchlistStore` reads the most recently modified one and removes the rest
/// on the next write.
@Model
public final class ServiceSelection {
    /// Identifiers of the subscribed services.
    public internal(set) var serviceIDs: [String] = []

    public internal(set) var dateModified: Date = Date.distantPast

    init(serviceIDs: [String], dateModified: Date) {
        self.serviceIDs = serviceIDs
        self.dateModified = dateModified
    }
}
