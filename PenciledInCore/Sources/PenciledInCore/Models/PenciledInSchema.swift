import Foundation
import SwiftData

/// The SwiftData schema and the one place that builds a model container.
public enum PenciledInSchema {
    /// The private iCloud container that holds the watchlist. Synced data is
    /// tied to this identifier. Do not rename it.
    public static let cloudKitContainerID = "iCloud.shane.PenciledIn"

    /// Where a model container keeps its data.
    public enum Storage: Sendable {
        /// On disk, synced through the private iCloud database. The real app.
        case cloudKit
        /// In memory with CloudKit off. Tests and previews.
        case inMemory
    }

    /// Every model type the app stores.
    public static var models: [any PersistentModel.Type] {
        [WatchlistEntry.self, ServiceSelection.self]
    }

    public static func makeContainer(storage: Storage) throws -> ModelContainer {
        let schema = Schema(models)
        let configuration: ModelConfiguration
        switch storage {
        case .cloudKit:
            configuration = ModelConfiguration(
                schema: schema,
                cloudKitDatabase: .private(cloudKitContainerID)
            )
        case .inMemory:
            configuration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: true,
                cloudKitDatabase: .none
            )
        }
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
