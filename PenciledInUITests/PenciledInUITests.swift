//
//  PenciledInUITests.swift
//  PenciledInUITests
//
//  Created by Shane Schilling on 12/21/26.
//

import Foundation
import Testing
import XCUIAutomation

/// Every UI test, one at a time: they share one simulator and one copy of the
/// app, so no two may run together. The suites nest here to inherit that.
@Suite(.serialized)
enum AppUITests {}

/// The Watchlist's main flows, driven with the remote. Every launch keeps its
/// data in memory, out of iCloud, and off the network. See `AppDependencies`.
extension AppUITests {
    @MainActor
    @Suite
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

        /// Scores come from the app's sample source, never from the network.
        @Test func focusedPosterShowsItsScores() throws {
            try launch()
            defer { app.terminate() }
            try focusNewestPoster()

            let withScores = NSPredicate(
                format: "identifier == %@ AND value == %@",
                "watchlist-poster-movie/603", "IMDb 8.7, Rotten Tomatoes 83 percent")
            #expect(app.buttons.matching(withScores).firstMatch.waitForExistence(timeout: 5))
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
}

/// Adding titles from Discover and from Search, driven with the remote. The
/// titles come from the app's sample catalog, never from the network.
extension AppUITests {
    @MainActor
    @Suite
    struct BrowseUITests {
        let app = XCUIApplication()
        let remote = XCUIRemote.shared

        private func tab(_ name: String) -> XCUIElement { app.buttons[name].firstMatch }

        /// Launches the app with an empty watchlist. Follow every call with
        /// `defer { app.terminate() }`; see `WatchlistUITests.launch`.
        private func launch() throws {
            app.launchArguments.append("-ui-testing")
            app.launch()
            try #require(app.staticTexts["Watchlist"].waitForExistence(timeout: 10))
        }

        /// Presses each direction in turn, a few times, until the element has
        /// focus.
        @discardableResult
        private func moveFocus(
            to element: XCUIElement, pressing directions: [XCUIRemote.Button], limit: Int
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

        /// Moves focus up to the tab bar, then along it. Focusing a tab shows its
        /// screen.
        private func showTab(_ name: String) throws {
            let names = ["Watchlist", "Discover", "Search", "Settings"]
            var presses = 0
            while !names.contains(where: { tab($0).hasFocus }) {
                try #require(presses < 6, "Focus never reached the tab bar")
                remote.press(.up)
                presses += 1
            }
            try #require(moveFocus(to: tab(name), pressing: [.right, .left], limit: 3))
        }

        private func expectOnWatchlist(_ titleID: String) throws {
            try showTab("Watchlist")
            #expect(app.buttons["watchlist-poster-\(titleID)"].waitForExistence(timeout: 5))
            #expect(app.staticTexts["watchlist-count"].label == "1 title")
        }

        @Test func addingATitleFromDiscover() throws {
            try launch()
            defer { app.terminate() }
            try showTab("Discover")

            // The first title on the first shelf. See `SampleTitleCatalog`.
            let card = app.buttons["discover-trending-movie/9101"]
            try #require(card.waitForExistence(timeout: 10))
            // One press down reaches the first shelf; a second would reach the
            // next shelf.
            remote.press(.down)
            try #require(moveFocus(to: card, pressing: [.left], limit: 8))
            #expect(card.label == "Copper Season, movie, 2026, not on your list")

            remote.press(.select)

            let added = NSPredicate(
                format: "label == %@", "Copper Season, movie, 2026, on your list")
            #expect(app.buttons.matching(added).firstMatch.waitForExistence(timeout: 5))
            try expectOnWatchlist("movie/9101")
        }

        @Test func addingATitleFromSearch() throws {
            try launch()
            defer { app.terminate() }
            try showTab("Search")

            // A recent search stands in for typing, which the test runner cannot
            // do reliably on the tvOS keyboard.
            let recent = app.buttons["search-recent-matrix"]
            try #require(recent.waitForExistence(timeout: 10))
            // Down passes the keyboard and lands on whichever recent search
            // is nearest; left reaches the first.
            try #require(moveFocus(to: recent, pressing: [.down, .left], limit: 3))
            remote.press(.select)

            let result = app.buttons["search-result-movie/603"]
            try #require(result.waitForExistence(timeout: 10))
            #expect(app.buttons["search-result-tv/711"].exists)
            #expect(!app.buttons["search-result-movie/9101"].exists)

            // The results appear above the recent searches.
            remote.press(.up)
            try #require(moveFocus(to: result, pressing: [.left, .right], limit: 3))
            #expect(result.label == "The Matrix, movie, 1999, not on your list")

            remote.press(.select)

            let added = NSPredicate(format: "label == %@", "The Matrix, movie, 1999, on your list")
            #expect(app.buttons.matching(added).firstMatch.waitForExistence(timeout: 5))
            try expectOnWatchlist("movie/603")
        }
    }
}
