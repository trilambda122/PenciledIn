import Foundation
import Testing

@testable import PenciledInCore

@MainActor
@Suite("Settings view model")
struct SettingsViewModelTests {
    let fixture: StoreFixture
    let syncStatus = SyncStatus(checker: FixedCloudAccountChecker(.available))

    init() throws {
        fixture = try StoreFixture()
    }

    func makeViewModel(
        store: (any WatchlistStore)? = nil, sync: SyncStatus? = nil, version: String? = "1.0"
    ) -> SettingsViewModel {
        let clock = fixture.clock
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return SettingsViewModel(
            store: store ?? fixture.store, syncStatus: sync ?? syncStatus, version: version,
            now: { clock.now }, calendar: calendar, locale: Locale(identifier: "en_US"))
    }

    // MARK: My services

    @Test("The tiles are the eight subscription services, in a fixed order")
    func tiles() {
        let viewModel = makeViewModel()
        viewModel.refresh()
        #expect(
            viewModel.tiles.map(\.name) == [
                "Netflix", "HBO Max", "Hulu", "Disney+", "Prime Video", "Apple TV", "Peacock",
                "Paramount+",
            ])
        #expect(viewModel.tiles.allSatisfy { !$0.isSubscribed })
        #expect(viewModel.tiles.allSatisfy { $0.statusText == "Not selected" })
    }

    @Test("Choosing a service stores every plan of it, and choosing again removes them")
    func toggle() throws {
        let viewModel = makeViewModel()
        viewModel.refresh()

        viewModel.toggle("netflix")
        #expect(try fixture.store.subscribedProviderIDs() == [8, 175, 1796])
        #expect(viewModel.tiles.first?.isSubscribed == true)
        #expect(viewModel.tiles.first?.statusText == "Subscribed")
        #expect(viewModel.tiles.filter(\.isSubscribed).count == 1)

        viewModel.toggle("paramount")
        #expect(try fixture.store.subscribedProviderIDs() == [8, 175, 1796, 531, 2303, 2616])

        viewModel.toggle("netflix")
        #expect(try fixture.store.subscribedProviderIDs() == [531, 2303, 2616])
        #expect(viewModel.tiles.filter(\.isSubscribed).map(\.name) == ["Paramount+"])
        #expect(viewModel.errorMessage == nil)
    }

    @Test("A service counts as subscribed when any one of its plans is stored")
    func partial() throws {
        try fixture.store.setSubscribedProviderIDs([1796])
        let viewModel = makeViewModel()
        viewModel.refresh()
        #expect(viewModel.tiles.first?.isSubscribed == true)

        // Turning it off removes that plan and adds none.
        viewModel.toggle("netflix")
        #expect(try fixture.store.subscribedProviderIDs().isEmpty)
    }

    @Test("Identifiers that belong to no tile are kept")
    func unknownKept() throws {
        try fixture.store.setSubscribedProviderIDs([99_999])
        let viewModel = makeViewModel()
        viewModel.refresh()
        viewModel.toggle("hulu")
        viewModel.toggle("hulu")
        #expect(try fixture.store.subscribedProviderIDs() == [99_999])
    }

    @Test("A change synced from another Apple TV is not undone by the next choice")
    func syncedChangeKept() throws {
        let viewModel = makeViewModel()
        viewModel.refresh()
        // Arrives after the screen last read the selection.
        try fixture.store.setSubscribedProviderIDs([15])
        viewModel.toggle("disney")
        #expect(try fixture.store.subscribedProviderIDs() == [15, 337])
    }

    @Test("Refreshing shows a selection made elsewhere")
    func refresh() throws {
        let viewModel = makeViewModel()
        viewModel.refresh()
        try fixture.store.setSubscribedProviderIDs([1899])
        viewModel.refresh()
        #expect(viewModel.tiles.filter(\.isSubscribed).map(\.name) == ["HBO Max"])
    }

    @Test("An unknown service is ignored")
    func unknownService() throws {
        let viewModel = makeViewModel()
        viewModel.toggle("plutotv")
        viewModel.toggle("evil")
        #expect(try fixture.store.subscribedProviderIDs().isEmpty)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("A failed change shows a plain message and leaves the tiles as they were")
    func failedChange() {
        let viewModel = makeViewModel(store: FailingWatchlistStore())
        viewModel.refresh()
        viewModel.toggle("netflix")
        #expect(viewModel.errorMessage == "That change could not be saved. Try again.")
        #expect(viewModel.tiles.allSatisfy { !$0.isSubscribed })
        viewModel.dismissError()
        #expect(viewModel.errorMessage == nil)
    }

    @Test("Every subscription service is one the app can open, with provider numbers")
    func subscriptionServices() {
        let services = StandardLinkAllowList.subscriptionServices
        #expect(services.count == 8)
        var seen: Set<Int> = []
        for service in services {
            #expect(!service.tmdbProviderIDs.isEmpty)
            // No number belongs to two services.
            #expect(seen.isDisjoint(with: service.tmdbProviderIDs))
            seen.formUnion(service.tmdbProviderIDs)
        }
    }

    // MARK: Sync

    func values(_ viewModel: SettingsViewModel, titleCount: Int = 14) -> [String] {
        viewModel.syncRows(titleCount: titleCount).map(\.value)
    }

    @Test("The sync card has three rows")
    func rows() async {
        let viewModel = makeViewModel()
        #expect(
            viewModel.syncRows(titleCount: 14).map(\.label) == [
                "iCloud", "Last synced", "Titles on your list",
            ])
        #expect(values(viewModel) == ["Checking", "Checking", "14"])

        await viewModel.refreshSync()
        #expect(values(viewModel) == ["On", "Not yet", "14"])
        #expect(values(viewModel, titleCount: -1).last == "0")
    }

    @Test(
        "Without iCloud the card says so, and claims no sync",
        arguments: [
            (CloudAccountState.signedOut, "Signed out"), (.restricted, "Restricted"),
            (.unknown, "Unavailable"),
        ])
    func noAccount(state: CloudAccountState, text: String) async {
        let sync = SyncStatus(checker: FixedCloudAccountChecker(state))
        sync.recordSync(finishedAt: fixture.clock.now, succeeded: true)
        let viewModel = makeViewModel(sync: sync)
        await viewModel.refreshSync()
        #expect(values(viewModel) == [text, "Not syncing", "14"])
    }

    @Test(
        "The last sync is described by how long ago it was",
        arguments: [
            (0.0, "Just now"), (59, "Just now"), (-30, "Just now"), (60, "1 minute ago"),
            (150, "2 minutes ago"), (3_599, "59 minutes ago"), (3_600, "1 hour ago"),
            (7_300, "2 hours ago"), (86_399, "23 hours ago"), (86_400, "January 14"),
        ])
    func lastSynced(secondsAgo: Double, expected: String) async {
        let viewModel = makeViewModel()
        await viewModel.refreshSync()
        syncStatus.recordSync(
            finishedAt: fixture.clock.now.addingTimeInterval(-secondsAgo), succeeded: true)
        #expect(values(viewModel)[1] == expected)
    }

    @Test("A failed sync is reported until one succeeds")
    func failedSync() async {
        let viewModel = makeViewModel()
        await viewModel.refreshSync()
        syncStatus.recordSync(finishedAt: fixture.clock.now, succeeded: true)
        syncStatus.recordSync(finishedAt: fixture.clock.now, succeeded: false)
        #expect(values(viewModel)[1] == "Could not sync")

        syncStatus.recordSync(finishedAt: fixture.clock.now, succeeded: true)
        #expect(values(viewModel)[1] == "Just now")
    }

    @Test("An older sync reported late does not replace a newer one")
    func outOfOrder() {
        let newer = fixture.clock.now
        syncStatus.recordSync(finishedAt: newer, succeeded: true)
        syncStatus.recordSync(finishedAt: newer.addingTimeInterval(-500), succeeded: true)
        #expect(syncStatus.lastSynced == newer)
    }

    // MARK: Credits and version

    @Test("The credits are the required wording, word for word")
    func credits() {
        #expect(
            SettingsViewModel.credits == [
                "This product uses the TMDB API but is not endorsed or certified by TMDB.",
                "Streaming availability is provided by JustWatch.",
                "Ratings are provided by OMDb.",
            ])
    }

    @Test(
        "The version is shown only when it is a plain version number",
        arguments: [
            ("1.0", "Version 1.0"), ("2.10.3", "Version 2.10.3"), ("7", "Version 7"),
            ("", "Version unknown"), ("1.0 beta", "Version unknown"),
            ("$(MARKETING_VERSION)", "Version unknown"), ("1..0", "Version unknown"),
        ])
    func version(raw: String, expected: String) {
        #expect(makeViewModel(version: raw).versionText == expected)
    }

    @Test("A missing version says so")
    func noVersion() {
        let viewModel = makeViewModel(version: nil)
        #expect(viewModel.versionText == "Version unknown")
        #expect(viewModel.appName == "Penciled In")
    }
}
