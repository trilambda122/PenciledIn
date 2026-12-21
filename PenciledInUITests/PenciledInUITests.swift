//
//  PenciledInUITests.swift
//  PenciledInUITests
//
//  Created by Shane Schilling on 12/21/26.
//

import Foundation
import Testing
import XCUIAutomation

/// The Watchlist's main flows, driven with the remote. Every launch keeps its
/// data in memory, out of iCloud, and off the network. See `AppDependencies`.
///
/// Serialized: the tests share one simulator and one copy of the app.
@MainActor
@Suite(.serialized)
struct WatchlistUITests {
    let app = XCUIApplication()
    let remote = XCUIRemote.shared

    /// The newest seeded title, which the grid lists first. See `SampleData`.
    private var newestPoster: XCUIElement { app.buttons["watchlist-poster-movie/603"] }
    // Dialog buttons are looked up with `firstMatch`: tvOS lists each one
    // twice, one nested in the other.
    private var countNote: XCUIElement { app.staticTexts["watchlist-count"] }

    /// Launches the app and waits for the Watchlist to appear. Follow every
    /// call with `defer { app.terminate() }`.
    ///
    /// Each test ends its own copy of the app. Left running, the copy is ended
    /// by the next test's launch instead, and the test runner then loses track
    /// of the new copy and reports it as not running.
    private func launch(seeded: Bool = true) throws {
        app.launchArguments.append("-ui-testing")
        if seeded {
            app.launchArguments.append("-seed-watchlist")
        }
        app.launch()
        try #require(app.staticTexts["Watchlist"].waitForExistence(timeout: 10))
    }

    /// Waits for the handwritten count beside the heading to read `text`.
    private func expectCount(_ text: String) {
        let matches = app.staticTexts.matching(
            NSPredicate(format: "identifier == %@ AND label == %@", "watchlist-count", text))
        let found = matches.firstMatch.waitForExistence(timeout: 5)
        #expect(found, "Count note reads \"\(countNote.exists ? countNote.label : "nothing")\"")
    }

    /// Presses each direction in turn, a few times, until the element has
    /// focus.
    @discardableResult
    private func moveFocus(
        to element: XCUIElement, pressing directions: [XCUIRemote.Button], limit: Int = 8
    ) -> Bool {
        if element.hasFocus { return true }
        for direction in directions {
            for _ in 0..<limit {
                remote.press(direction)
                if element.hasFocus { return true }
            }
        }
        return false
    }

    private func focusNewestPoster() throws {
        try #require(newestPoster.waitForExistence(timeout: 10))
        try #require(moveFocus(to: newestPoster, pressing: [.down, .left], limit: 3))
    }

    /// Moves focus from the grid's top row up to the filter row, then along
    /// it. One press up only: a second would reach the tab bar.
    private func focusFilter(_ name: String) throws -> XCUIElement {
        let filter = app.buttons["watchlist-filter-\(name)"]
        remote.press(.up)
        try #require(moveFocus(to: filter, pressing: [.right, .left], limit: 6))
        return filter
    }

    /// The app starts and stays running. A model the store cannot load would
    /// stop it here.
    @Test func appLaunchesToAnEmptyWatchlist() throws {
        try launch(seeded: false)
        defer { app.terminate() }
        #expect(app.staticTexts["Nothing penciled in yet"].exists)
        #expect(!countNote.exists)
        #expect(app.state == .runningForeground)
    }

    @Test func seededWatchlistShowsEveryTitleNewestFirst() throws {
        try launch()
        defer { app.terminate() }
        try #require(newestPoster.waitForExistence(timeout: 10))
        expectCount("9 titles, newest first")
        let first = newestPoster.frame
        let second = app.buttons["watchlist-poster-tv/1396"].frame
        #expect(first.minX < second.minX)
        #expect(abs(first.minY - second.minY) < 1)
    }

    @Test func filteringToMoviesHidesTVShows() throws {
        try launch()
        defer { app.terminate() }
        try focusNewestPoster()

        let movies = try focusFilter("movies")
        remote.press(.select)

        #expect(app.buttons["watchlist-poster-tv/1396"].waitForNonExistence(timeout: 5))
        #expect(newestPoster.exists)
        expectCount("5 titles, newest first")
        #expect(movies.isSelected)
    }

    @Test func markingATitleWatched() throws {
        try launch()
        defer { app.terminate() }
        try focusNewestPoster()
        #expect(newestPoster.label == "The Matrix, movie, unwatched")

        remote.press(.select)
        let markWatched = app.buttons["Mark Watched"].firstMatch
        try #require(markWatched.waitForExistence(timeout: 5))
        try #require(moveFocus(to: markWatched, pressing: [.up, .down]))
        remote.press(.select)

        #expect(markWatched.waitForNonExistence(timeout: 5))
        #expect(newestPoster.label == "The Matrix, movie, watched")

        // The Watched filter now includes it.
        try #require(moveFocus(to: newestPoster, pressing: [.down, .left], limit: 2))
        _ = try focusFilter("watched")
        remote.press(.select)
        #expect(app.buttons["watchlist-poster-tv/1396"].waitForNonExistence(timeout: 5))
        #expect(newestPoster.exists)
        expectCount("3 titles, newest first")
    }

    @Test func removingATitle() throws {
        try launch()
        defer { app.terminate() }
        try focusNewestPoster()

        remote.press(.select)
        let removeFromList = app.buttons["Remove from Watchlist"].firstMatch
        try #require(removeFromList.waitForExistence(timeout: 5))
        try #require(moveFocus(to: removeFromList, pressing: [.down, .up]))
        remote.press(.select)

        // Removal asks first.
        let confirm = app.buttons["Remove"].firstMatch
        try #require(confirm.waitForExistence(timeout: 5))
        try #require(moveFocus(to: confirm, pressing: [.up, .down, .left, .right]))
        remote.press(.select)

        #expect(newestPoster.waitForNonExistence(timeout: 5))
        expectCount("8 titles, newest first")
    }
}
