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

    private let dependencies: AppDependencies

    init() {
        dependencies = AppDependencies.forLaunch()
    }

    var body: some Scene {
        WindowGroup {
            RootView(dependencies: dependencies)
        }
        .modelContainer(dependencies.modelContainer)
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
        // A failure here leaves the duplicates in place for the next attempt.
        // The watchlist still works: the store always acts on the oldest copy.
        _ = try? dependencies.store.removeDuplicateEntries()
    }
}
