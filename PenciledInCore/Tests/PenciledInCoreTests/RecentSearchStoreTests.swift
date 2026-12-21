import Foundation
import Testing

@testable import PenciledInCore

@MainActor
@Suite("Recent searches")
struct RecentSearchStoreTests {
    /// A `UserDefaults` suite of its own, removed when the test ends.
    private final class Defaults {
        let name = "PenciledInTests.\(UUID().uuidString)"
        let defaults: UserDefaults

        init() throws {
            defaults = try #require(UserDefaults(suiteName: name))
        }

        deinit {
            UserDefaults().removePersistentDomain(forName: name)
        }
    }

    @Test("Starts empty")
    func startsEmpty() throws {
        let scratch = try Defaults()
        #expect(UserDefaultsRecentSearchStore(defaults: scratch.defaults).recentSearches() == [])
        #expect(InMemoryRecentSearchStore().recentSearches() == [])
    }

    @Test("Newest search comes first")
    func newestFirst() throws {
        let scratch = try Defaults()
        let store = UserDefaultsRecentSearchStore(defaults: scratch.defaults)
        store.record("harbor")
        store.record("low orbit")
        store.record("heist")
        #expect(store.recentSearches() == ["heist", "low orbit", "harbor"])
    }

    @Test("Searches survive a new store on the same defaults")
    func persists() throws {
        let scratch = try Defaults()
        UserDefaultsRecentSearchStore(defaults: scratch.defaults).record("harbor")
        #expect(
            UserDefaultsRecentSearchStore(defaults: scratch.defaults).recentSearches()
                == ["harbor"])
    }

    @Test("A repeated search moves to the front, whatever its letter case")
    func repeatMovesToFront() {
        let store = InMemoryRecentSearchStore()
        store.record("harbor")
        store.record("heist")
        store.record("HARBOR")
        #expect(store.recentSearches() == ["HARBOR", "heist"])
    }

    @Test("Only the five newest are kept")
    func limit() {
        let store = InMemoryRecentSearchStore()
        for number in 1...7 {
            store.record("search \(number)")
        }
        #expect(
            store.recentSearches()
                == ["search 7", "search 6", "search 5", "search 4", "search 3"])
    }

    @Test("Space around and inside a search is tidied")
    func tidiesSpace() {
        let store = InMemoryRecentSearchStore()
        store.record("  low \n  orbit ")
        #expect(store.recentSearches() == ["low orbit"])
    }

    @Test("Empty and overlong searches are not kept", arguments: ["", "   ", "\n"])
    func rejectsEmpty(query: String) {
        let store = InMemoryRecentSearchStore(["harbor"])
        store.record(query)
        store.record(String(repeating: "a", count: RecentSearchRules.maximumLength + 1))
        #expect(store.recentSearches() == ["harbor"])
    }

    @Test("A search of exactly the maximum length is kept")
    func maximumLength() {
        let store = InMemoryRecentSearchStore()
        let longest = String(repeating: "a", count: RecentSearchRules.maximumLength)
        store.record(longest)
        #expect(store.recentSearches() == [longest])
    }

    @Test("A damaged or edited saved list is cleaned when read")
    func damagedStorage() throws {
        let scratch = try Defaults()
        let overlong = String(repeating: "x", count: 500)
        scratch.defaults.set(
            ["harbor", "  ", "Harbor", overlong, "a", "b", "c", "d", "e"],
            forKey: UserDefaultsRecentSearchStore.key)
        let store = UserDefaultsRecentSearchStore(defaults: scratch.defaults)
        #expect(store.recentSearches() == ["harbor", "a", "b", "c", "d"])
    }

    @Test("A saved value of the wrong type reads as no searches")
    func wrongType() throws {
        let scratch = try Defaults()
        scratch.defaults.set(42, forKey: UserDefaultsRecentSearchStore.key)
        let store = UserDefaultsRecentSearchStore(defaults: scratch.defaults)
        #expect(store.recentSearches() == [])
        store.record("harbor")
        #expect(store.recentSearches() == ["harbor"])
    }
}
