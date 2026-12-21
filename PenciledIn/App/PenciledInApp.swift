//
//  PenciledInApp.swift
//  PenciledIn
//
//  Created by Shane Schilling on 12/21/26.
//

import PenciledInCore
import SwiftData
import SwiftUI

@main
struct PenciledInApp: App {
    @Environment(\.scenePhase) private var scenePhase

    private let modelContainer: ModelContainer

    init() {
        // Test runs keep their data in memory with CloudKit off, so they never
        // read or write the real watchlist in iCloud.
        let storage: PenciledInSchema.Storage = Self.isRunningTests ? .inMemory : .cloudKit
        do {
            modelContainer = try PenciledInSchema.makeContainer(storage: storage)
        } catch {
            fatalError("Could not create the model container: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(modelContainer)
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                removeDuplicateEntries()
            }
        }
    }

    /// Collapses copies of a title that two Apple TVs added while offline.
    /// Runs each time the app becomes active, which picks up anything iCloud
    /// delivered while it was in the background.
    private func removeDuplicateEntries() {
        let store = SwiftDataWatchlistStore(modelContext: modelContainer.mainContext)
        // A failure here leaves the duplicates in place for the next attempt.
        // The watchlist still works: the store always acts on the oldest copy.
        _ = try? store.removeDuplicateEntries()
    }

    /// True when the app is hosting unit tests or was launched by a UI test.
    /// UI tests pass the `-ui-testing` launch argument.
    private static var isRunningTests: Bool {
        let process = ProcessInfo.processInfo
        return process.arguments.contains("-ui-testing")
            || process.environment["XCTestConfigurationFilePath"] != nil
    }
}
