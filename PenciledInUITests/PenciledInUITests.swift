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
        // Alert buttons are looked up with `firstMatch`: tvOS lists each one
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

        /// Selects the newest poster and waits for its Detail screen.
        private func openNewestTitle() throws {
            try focusNewestPoster()
            remote.press(.select)
            try #require(app.buttons["detail-watched"].waitForExistence(timeout: 5))
        }

        /// Leaves the Detail screen with the Menu button.
        private func closeDetail() throws {
            remote.press(.menu)
            try #require(app.buttons["detail-watched"].waitForNonExistence(timeout: 5))
            try #require(newestPoster.waitForExistence(timeout: 5))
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

            try openNewestTitle()
            let toggle = app.buttons["detail-watched"]
            #expect(toggle.label == "Mark Watched")
            try #require(moveFocus(to: toggle, pressing: [.right, .left], limit: 4))
            remote.press(.select)

            let unwatch = NSPredicate(
                format: "identifier == %@ AND label == %@", "detail-watched", "Mark Unwatched")
            #expect(app.buttons.matching(unwatch).firstMatch.waitForExistence(timeout: 5))
            try closeDetail()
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
            try openNewestTitle()
            let remove = app.buttons["detail-remove"]
            try #require(moveFocus(to: remove, pressing: [.right, .left], limit: 4))
            remote.press(.select)

            // Removal asks first.
            let confirm = app.buttons["Remove"].firstMatch
            try #require(confirm.waitForExistence(timeout: 5))
            try #require(moveFocus(to: confirm, pressing: [.up, .down, .left, .right]))
            remote.press(.select)

            // Detail closes, and the title is gone from the grid.
            #expect(app.buttons["detail-remove"].waitForNonExistence(timeout: 5))
            #expect(newestPoster.waitForNonExistence(timeout: 5))
            expectCount("8 titles, newest first")
        }

        /// Details, scores and links come from the app's sample services.
        @Test func selectingAPosterOpensItsDetails() throws {
            try launch()
            defer { app.terminate() }
            try openNewestTitle()

            #expect(app.descendants(matching: .any)["detail-title"].label == "The Matrix")
            #expect(
                app.staticTexts["detail-metadata"].label
                    == "1999 · Movie · 2h 16m · Action, Science Fiction")
            #expect(app.staticTexts["detail-note"].label.hasPrefix("penciled in "))
            #expect(app.descendants(matching: .any)["IMDb score 8.7"].firstMatch.exists)
            #expect(app.descendants(matching: .any)["Metacritic score 73"].firstMatch.exists)
            #expect(app.staticTexts["Streaming data from JustWatch"].exists)
            #expect(app.staticTexts["Keanu Reeves"].exists)
            #expect(app.buttons["detail-trailer"].exists)

            // The main button names the household's service and takes focus.
            let watch = app.buttons["detail-watch"]
            try #require(watch.waitForExistence(timeout: 5))
            #expect(watch.label == "Watch on HBO Max")
            try #require(moveFocus(to: watch, pressing: [.left], limit: 4))

            // A test run never leaves the app, so the viewer is told the
            // streaming app could not be opened.
            remote.press(.select)
            let message = "HBO Max could not be opened. Check that its app is installed."
            #expect(app.staticTexts[message].firstMatch.waitForExistence(timeout: 5))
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
            let card = app.buttons["discover-popularOnStreaming-movie/9401"]
            try #require(card.waitForExistence(timeout: 10))
            // Two presses down pass the service and decade rows and a third
            // reaches the first shelf; a fourth would reach the next shelf.
            remote.press(.down)
            remote.press(.down)
            remote.press(.down)
            try #require(moveFocus(to: card, pressing: [.left], limit: 8))
            #expect(card.label == "Paper Lanterns, movie, 2026, not on your list")

            remote.press(.select)

            let added = NSPredicate(
                format: "label == %@", "Paper Lanterns, movie, 2026, on your list")
            #expect(app.buttons.matching(added).firstMatch.waitForExistence(timeout: 5))
            try expectOnWatchlist("movie/9401")
        }

        @Test func filteringDiscoverByService() throws {
            try launch()
            defer { app.terminate() }
            try showTab("Discover")

            // See `SampleTitleCatalog`: The Matrix is on HBO Max, Breaking Bad
            // on Netflix.
            let matrix = app.buttons["discover-popularOnStreaming-movie/603"]
            let breakingBad = app.buttons["discover-popularOnStreaming-tv/1396"]
            let trending = app.buttons["discover-trending-movie/9101"]
            let heading = app.staticTexts["discover-popularOnStreaming-heading"]
            try #require(matrix.waitForExistence(timeout: 10))
            #expect(breakingBad.exists)
            #expect(trending.exists)
            #expect(heading.label == "Popular on streaming")
            #expect(app.buttons["discover-filter-all"].isSelected)

            // One press down from the tab bar reaches the filter row.
            let netflix = app.buttons["discover-filter-service-netflix"]
            remote.press(.down)
            try #require(moveFocus(to: netflix, pressing: [.right, .left], limit: 10))
            remote.press(.select)

            // Only what is on Netflix is left, on the one shelf that a
            // service can narrow.
            #expect(matrix.waitForNonExistence(timeout: 5))
            #expect(breakingBad.exists)
            #expect(!trending.exists)
            #expect(heading.label == "Popular on Netflix")
            #expect(netflix.isSelected)
            #expect(!app.buttons["discover-filter-all"].isSelected)

            // All brings every shelf back.
            let all = app.buttons["discover-filter-all"]
            try #require(moveFocus(to: all, pressing: [.left], limit: 10))
            remote.press(.select)
            #expect(matrix.waitForExistence(timeout: 5))
            #expect(trending.waitForExistence(timeout: 5))
        }

        @Test func filteringDiscoverByDecadeAndService() throws {
            try launch()
            defer { app.terminate() }
            try showTab("Discover")

            let popular = app.buttons["discover-popularOnStreaming-movie/9401"]
            try #require(popular.waitForExistence(timeout: 10))
            #expect(app.buttons["discover-decade-any"].isSelected)
            // TV shows or movies is offered only for a decade.
            #expect(!app.buttons["discover-kind-tv"].exists)

            // Two presses down from the tab bar reach the decade row.
            let aughts = app.buttons["discover-decade-2000s"]
            remote.press(.down)
            remote.press(.down)
            try #require(moveFocus(to: aughts, pressing: [.right, .left], limit: 10))
            remote.press(.select)

            // See `SampleTitleCatalog`. Of the 2000s TV shows, Breaking Bad
            // is a crime drama on Netflix and Threat Matrix an action drama
            // on Hulu and Netflix. The one 2000s movie, The Matrix Reloaded,
            // is science fiction and action on HBO Max.
            let dramaHeading = app.staticTexts["discover-topRated-drama-heading"]
            let crimeHeading = app.staticTexts["discover-topRated-crime-heading"]
            let breakingBadDrama = app.buttons["discover-topRated-drama-tv/1396"]
            let threatMatrixDrama = app.buttons["discover-topRated-drama-tv/711"]
            try #require(breakingBadDrama.waitForExistence(timeout: 5))
            #expect(threatMatrixDrama.exists)
            #expect(app.buttons["discover-topRated-crime-tv/1396"].exists)
            #expect(app.buttons["discover-topRated-actionAdventure-tv/711"].exists)
            #expect(dramaHeading.label == "Drama, 2000s TV shows")
            #expect(crimeHeading.exists)
            // A genre with nothing has no shelf, and the usual shelves are gone.
            #expect(!app.staticTexts["discover-topRated-comedy-heading"].exists)
            #expect(!app.staticTexts["discover-topRated-animation-heading"].exists)
            #expect(!popular.exists)
            #expect(aughts.isSelected)
            let shows = app.buttons["discover-kind-tv"]
            let movies = app.buttons["discover-kind-movie"]
            #expect(shows.isSelected)

            // Along the same row, Movies.
            try #require(moveFocus(to: movies, pressing: [.right], limit: 10))
            remote.press(.select)
            let reloaded = app.buttons["discover-topRated-sciFiFantasy-movie/604"]
            try #require(reloaded.waitForExistence(timeout: 5))
            #expect(app.buttons["discover-topRated-actionAdventure-movie/604"].exists)
            #expect(!dramaHeading.exists)
            #expect(movies.isSelected)
            #expect(!shows.isSelected)

            // One press up reaches the service row. Hulu has no 2000s movie.
            let hulu = app.buttons["discover-filter-service-hulu"]
            let notice = app.staticTexts["discover-decade-notice"]
            remote.press(.up)
            try #require(moveFocus(to: hulu, pressing: [.left, .right], limit: 10))
            remote.press(.select)
            #expect(notice.waitForExistence(timeout: 5))
            #expect(!reloaded.exists)

            // It has one 2000s TV show, a drama and an action show.
            remote.press(.down)
            try #require(moveFocus(to: shows, pressing: [.right, .left], limit: 12))
            remote.press(.select)
            #expect(threatMatrixDrama.waitForExistence(timeout: 5))
            #expect(!breakingBadDrama.exists)
            #expect(!crimeHeading.exists)
            #expect(!notice.exists)
            #expect(aughts.isSelected)

            // Any decade leaves the service filter on its own again.
            let any = app.buttons["discover-decade-any"]
            try #require(moveFocus(to: any, pressing: [.left], limit: 12))
            remote.press(.select)
            #expect(app.buttons["discover-popularOnStreaming-tv/9004"].waitForExistence(timeout: 5))
            #expect(!threatMatrixDrama.exists)
            #expect(!shows.exists)
            #expect(hulu.isSelected)
        }

        @Test func openingDetailsFromDiscover() throws {
            try launch()
            defer { app.terminate() }
            try showTab("Discover")

            let card = app.buttons["discover-popularOnStreaming-movie/9401"]
            try #require(card.waitForExistence(timeout: 10))
            remote.press(.down)
            remote.press(.down)
            remote.press(.down)
            try #require(moveFocus(to: card, pressing: [.left], limit: 8))

            // A long press opens the details of a title that is not on the
            // list, without adding it.
            remote.press(.select, forDuration: 1.2)
            let add = app.buttons["detail-add"]
            try #require(add.waitForExistence(timeout: 5))
            #expect(app.descendants(matching: .any)["detail-title"].label == "Paper Lanterns")
            #expect(!app.buttons["detail-remove"].exists)

            // Adding it there swaps the button for the two that change it.
            try #require(moveFocus(to: add, pressing: [.left, .right], limit: 3))
            remote.press(.select)
            #expect(app.buttons["detail-watched"].waitForExistence(timeout: 5))
            #expect(app.buttons["detail-remove"].exists)

            remote.press(.menu)
            try #require(add.waitForNonExistence(timeout: 5))
            let onList = NSPredicate(
                format: "label == %@", "Paper Lanterns, movie, 2026, on your list")
            try #require(app.buttons.matching(onList).firstMatch.waitForExistence(timeout: 5))

            // Selecting a title that is already on the list opens its details.
            try #require(moveFocus(to: card, pressing: [.left, .right], limit: 2))
            remote.press(.select)
            try #require(app.buttons["detail-watched"].waitForExistence(timeout: 5))
            remote.press(.menu)
            try #require(app.buttons["detail-watched"].waitForNonExistence(timeout: 5))

            // After a long press and back, an ordinary press still adds.
            let next = app.buttons["discover-popularOnStreaming-tv/1396"]
            try #require(moveFocus(to: next, pressing: [.right], limit: 2))
            remote.press(.select, forDuration: 1.2)
            try #require(add.waitForExistence(timeout: 5))
            remote.press(.menu)
            try #require(add.waitForNonExistence(timeout: 5))
            #expect(next.label == "Breaking Bad, TV show, 2008, not on your list")
            try #require(moveFocus(to: next, pressing: [.left, .right], limit: 2))
            remote.press(.select)
            let nextOnList = NSPredicate(
                format: "label == %@", "Breaking Bad, TV show, 2008, on your list")
            #expect(app.buttons.matching(nextOnList).firstMatch.waitForExistence(timeout: 5))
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

/// Settings, driven with the remote.
extension AppUITests {
    @MainActor
    @Suite
    struct SettingsUITests {
        let app = XCUIApplication()
        let remote = XCUIRemote.shared

        private func tab(_ name: String) -> XCUIElement { app.buttons[name].firstMatch }

        /// Launches the app with the sample watchlist, whose household has
        /// Netflix and HBO Max. Follow every call with
        /// `defer { app.terminate() }`; see `WatchlistUITests.launch`.
        private func launch() throws {
            app.launchArguments += ["-ui-testing", "-seed-watchlist"]
            app.launch()
            try #require(app.staticTexts["Watchlist"].waitForExistence(timeout: 10))
        }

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

        private func tile(_ id: String) -> XCUIElement { app.buttons["settings-service-\(id)"] }

        /// Waits for a tile to read as subscribed or not.
        private func expect(_ id: String, reads value: String) {
            let match = NSPredicate(
                format: "identifier == %@ AND value == %@", "settings-service-\(id)", value)
            #expect(
                app.buttons.matching(match).firstMatch.waitForExistence(timeout: 5),
                "\(id) reads \"\(tile(id).value as? String ?? "nothing")\"")
        }

        @Test func settingsShowsServicesSyncCreditsAndVersion() throws {
            try launch()
            defer { app.terminate() }
            try showTab("Settings")
            try #require(tile("netflix").waitForExistence(timeout: 10))

            #expect(
                app.buttons.matching(
                    NSPredicate(format: "identifier BEGINSWITH %@", "settings-service-")
                ).count == 8)
            expect("netflix", reads: "Subscribed")
            expect("hbo", reads: "Subscribed")
            expect("hulu", reads: "Not selected")
            #expect(tile("hbo").label == "HBO Max")

            // The required credits, word for word.
            for credit in [
                "This product uses the TMDB API but is not endorsed or certified by TMDB.",
                "Streaming availability is provided by JustWatch.",
                "Ratings are provided by OMDb.",
            ] {
                #expect(app.staticTexts[credit].exists, "Missing credit: \(credit)")
            }

            let anything = app.descendants(matching: .any)
            #expect(anything["settings-sync-Titles on your list"].label == "Titles on your list: 9")
            // A test run keeps its data out of iCloud, and says so.
            #expect(anything["settings-sync-iCloud"].label == "iCloud: Signed out")
            #expect(anything["settings-version"].label.contains("Version 1"))

            // The layout reaches both side margins.
            let screen = app.windows.firstMatch.frame.width
            // A tile's frame includes room for its focus outline; the version
            // row sits 32 inside its card.
            #expect(abs(tile("netflix").frame.midX - (82 + 122) * screen / 1920) < 4)
            #expect(abs(anything["settings-version"].frame.maxX - (1838 - 32) * screen / 1920) < 4)
        }

        @Test func choosingAServiceChangesTheMyServicesFilter() throws {
            try launch()
            defer { app.terminate() }
            try showTab("Settings")
            try #require(tile("hulu").waitForExistence(timeout: 10))

            // Hulu streams two of the sample titles that Netflix and HBO Max
            // do not.
            remote.press(.down)
            try #require(moveFocus(to: tile("hulu"), pressing: [.right, .left], limit: 4))
            remote.press(.select)
            expect("hulu", reads: "Subscribed")

            // Choosing it again takes it away, and once more puts it back.
            remote.press(.select)
            expect("hulu", reads: "Not selected")
            remote.press(.select)
            expect("hulu", reads: "Subscribed")

            try showTab("Watchlist")
            let harborLights = app.buttons["watchlist-poster-tv/9004"]
            try #require(harborLights.waitForExistence(timeout: 10))
            // Down from the tab bar lands on the filter row or, failing
            // that, on the grid just beneath it.
            let filter = app.buttons["watchlist-filter-myServices"]
            remote.press(.down)
            if !moveFocus(to: filter, pressing: [.right, .left], limit: 6) {
                remote.press(.up)
                try #require(moveFocus(to: filter, pressing: [.right, .left], limit: 6))
            }
            remote.press(.select)

            // Harbor Lights is on Hulu only; Northbound is on nothing.
            #expect(app.buttons["watchlist-poster-movie/9001"].waitForNonExistence(timeout: 5))
            #expect(harborLights.exists)
        }
    }
}
