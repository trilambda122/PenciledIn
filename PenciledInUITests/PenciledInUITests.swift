//
//  PenciledInUITests.swift
//  PenciledInUITests
//
//  Created by Shane Schilling on 12/21/26.
//

import Testing
import XCUIAutomation

@MainActor
struct PenciledInUITests {
    let app = XCUIApplication()

    init() {
        // Keep test data in memory and out of iCloud. See PenciledInApp.
        app.launchArguments.append("-ui-testing")
        app.launch()
    }

    /// The app starts and stays running. A model the store cannot load would
    /// stop it here.
    @Test func appLaunches() {
        #expect(app.staticTexts["Penciled In"].waitForExistence(timeout: 10))
        #expect(app.state == .runningForeground)
    }

}
