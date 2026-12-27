import Foundation
import Observation

/// What the Detail screen has of a title's details.
public enum DetailContent: Equatable, Sendable {
    case loading
    case loaded(TitleDetail)
    /// The details could not be fetched. The screen offers a retry.
    case failed
}

/// One score on the Detail screen, on its own ticket stub.
public struct ScoreLine: Hashable, Identifiable, Sendable {
    /// The source, such as "Rotten Tomatoes".
    public let source: String
    /// The score as shown, such as "83%".
    public let value: String

    public var id: String { source }
}

/// One row under "Where to watch": a way of watching and the services that
/// offer it.
public struct WatchGroup: Hashable, Identifiable, Sendable {
    public struct Service: Hashable, Identifiable, Sendable {
        /// The TMDB watch-provider identifier.
        public let id: Int
        public let name: String
        /// Whether to draw the stub in cream: a service the household has,
        /// or the first one listed when they have none of them.
        public let isHighlighted: Bool
    }

    /// "Subscription", "Free" or "Rent or buy".
    public let label: String
    public let services: [Service]

    public var id: String { label }
}

/// The Detail screen: everything about one title, and the buttons that add
/// it, mark it watched, remove it, play its trailer, and open it in a
/// streaming app.
///
/// One view model is made for each title opened. The title's details are
/// required; scores and streaming links are extras, and a failure in either
/// leaves the rest of the screen as it is.
@MainActor
@Observable
public final class DetailViewModel {
    /// The most services shown in one "Where to watch" row.
    public static let maximumServicesPerGroup = 4
    /// The most cast members shown.
    public static let maximumCast = 5

    /// The title as it was known when the screen opened.
    public let title: TitleSummary
    public let listID: String

    public private(set) var content: DetailContent = .loading
    /// The ways to open the title in a streaming app. Empty until they are
    /// fetched, and when there are none.
    public private(set) var options: [StreamingOption] = []
    /// The TMDB provider identifiers of the household's services.
    public private(set) var subscribedProviderIDs: Set<Int> = []
    /// A plain message to show when something the viewer asked for could not
    /// be done. It never contains text from an underlying error.
    public private(set) var errorMessage: String?

    private let store: any WatchlistStore
    private let catalog: any TitleCatalog
    private let scoreBoard: ScoreBoard
    private let streamingLinks: any StreamingLinkProvider
    private let launcher: WatchLinkLauncher
    private let allowList: any LinkAllowList
    private let now: () -> Date
    private let calendar: Calendar
    private let locale: Locale
    private var hasLoadedOptions = false

    public init(
        title: TitleSummary,
        store: any WatchlistStore,
        catalog: any TitleCatalog,
        scoreBoard: ScoreBoard,
        streamingLinks: any StreamingLinkProvider,
        launcher: WatchLinkLauncher,
        allowList: any LinkAllowList = StandardLinkAllowList(),
        listID: String = WatchlistEntry.defaultListID,
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) {
        self.title = title
        self.store = store
        self.catalog = catalog
        self.scoreBoard = scoreBoard
        self.streamingLinks = streamingLinks
        self.launcher = launcher
        self.allowList = allowList
        self.listID = listID
        self.now = now
        self.calendar = calendar
        self.locale = locale
    }

    // MARK: Loading

    /// Fetches what the screen shows. Details, scores and streaming links
    /// are fetched at the same time; what has already arrived is not fetched
    /// again.
    public func load() async {
        if let providerIDs = try? store.subscribedProviderIDs() {
            subscribedProviderIDs = providerIDs
        }
        async let links: Void = loadOptions()
        async let scores: Void = scoreBoard.loadNow(
            tmdbID: title.tmdbID, mediaType: title.mediaType)
        await loadDetail()
        _ = await (links, scores)
    }

    /// Tries again after a failure.
    public func retry() async {
        guard content == .failed else { return }
        content = .loading
        await load()
    }

    private func loadDetail() async {
        if case .loaded = content { return }
        do {
            let detail = try await catalog.detail(tmdbID: title.tmdbID, mediaType: title.mediaType)
            content = .loaded(detail)
        } catch is CancellationError {
            // The screen closed. Leave the state for the next visit.
        } catch {
            content = .failed
        }
    }

    private func loadOptions() async {
        guard !hasLoadedOptions else { return }
        // A failure leaves no "Watch on" button, and is tried again on the
        // next load.
        if let fetched = try? await streamingLinks.options(
            tmdbID: title.tmdbID, mediaType: title.mediaType)
        {
            options = fetched
            hasLoadedOptions = true
        }
    }

    // MARK: What is shown

    /// The details, once loaded.
    public var detail: TitleDetail? {
        if case .loaded(let detail) = content { detail } else { nil }
    }

    /// The title's name: TMDB's current one when known.
    public var displayTitle: String {
        detail?.summary.title ?? title.title
    }

    /// The TMDB path of the title's logo art, shown in place of its name.
    public var logoPath: String? { detail?.logoPath }

    public var backdropPath: String? {
        detail?.summary.backdropPath ?? title.backdropPath
    }

    /// The line under the title, such as "1999 · Movie · 2h 16m · Action,
    /// Science Fiction" or "2008 · TV Show · 5 Seasons · Drama".
    public var metadataLine: String {
        var parts: [String] = []
        if let year = detail?.summary.releaseYear ?? title.releaseYear {
            parts.append(String(year))
        }
        parts.append(title.mediaType == .movie ? "Movie" : "TV Show")
        guard let detail else { return parts.joined(separator: " · ") }

        if title.mediaType == .tv {
            if let seasons = detail.numberOfSeasons, seasons > 0 {
                parts.append(seasons == 1 ? "1 Season" : "\(seasons) Seasons")
            }
        } else if let runtime = Self.runtimeText(minutes: detail.runtimeMinutes) {
            parts.append(runtime)
        }
        let genres = detail.genres.prefix(3)
        if !genres.isEmpty {
            parts.append(genres.joined(separator: ", "))
        }
        return parts.joined(separator: " · ")
    }

    /// A running time such as "2h 08m" or "45m". `nil` when unknown.
    static func runtimeText(minutes: Int?) -> String? {
        guard let minutes, minutes > 0, minutes < 6_000 else { return nil }
        let hours = minutes / 60
        let remainder = minutes % 60
        guard hours > 0 else { return "\(remainder)m" }
        return "\(hours)h \(remainder < 10 ? "0" : "")\(remainder)m"
    }

    public var synopsis: String? {
        guard let text = detail?.summary.overview ?? title.overview, !text.isEmpty else {
            return nil
        }
        return text
    }

    /// The title's entry on the list, if it is on it. The screen reads the
    /// entries through a SwiftData query and passes them in, so a change
    /// made on another Apple TV shows here too.
    public func entry(in entries: [WatchlistEntry]) -> WatchlistEntry? {
        entries.first { $0.listID == listID && $0.titleID == title.id }
    }

    /// The handwritten note for a title on the list, such as "penciled in
    /// December 14". The year is added when it is not this year.
    public func penciledInNote(for entry: WatchlistEntry) -> String {
        let sameYear = calendar.isDate(entry.dateAdded, equalTo: now(), toGranularity: .year)
        var style = Date.FormatStyle(
            locale: locale, calendar: calendar, timeZone: calendar.timeZone
        )
        .month(.wide).day()
        if !sameYear {
            style = style.year()
        }
        return "penciled in \(entry.dateAdded.formatted(style))"
    }

    /// The scores that are known, one per stub. A score the service did not
    /// return has no stub.
    public var scoreLines: [ScoreLine] {
        guard let scores = scoreBoard.scores(for: title.id) else { return [] }
        var lines: [ScoreLine] = []
        if let text = scores.imdbText {
            lines.append(ScoreLine(source: "IMDb", value: text))
        }
        if let text = scores.rottenTomatoesText {
            lines.append(ScoreLine(source: "Rotten Tomatoes", value: text))
        }
        if let text = scores.metacriticText {
            lines.append(ScoreLine(source: "Metacritic", value: text))
        }
        return lines
    }

    /// Where the title can be watched, grouped by subscription, free, and
    /// rent or buy. Empty groups are left out. The data is JustWatch's, by
    /// way of TMDB, and the screen credits it.
    public var whereToWatch: [WatchGroup] {
        guard let availability = detail?.availability else { return [] }
        var seen: Set<Int> = []
        let rentOrBuy = (availability.rent + availability.buy).filter {
            seen.insert($0.id).inserted
        }
        let rows = [
            ("Subscription", availability.subscription), ("Free", availability.free),
            ("Rent or buy", rentOrBuy),
        ]
        let streaming = availability.subscription + availability.free
        let hasOneOfTheirs = streaming.contains { subscribedProviderIDs.contains($0.id) }
        // With none of the household's services, the first listed stands out,
        // as the main service does on the Watchlist.
        let firstID = (streaming.first ?? rentOrBuy.first)?.id

        return rows.compactMap { label, providers in
            guard !providers.isEmpty else { return nil }
            let isStreaming = label != "Rent or buy"
            let services = providers.prefix(Self.maximumServicesPerGroup).map { provider in
                let highlighted =
                    hasOneOfTheirs
                    ? isStreaming && subscribedProviderIDs.contains(provider.id)
                    : provider.id == firstID && (isStreaming || streaming.isEmpty)
                return WatchGroup.Service(
                    id: provider.id, name: provider.name, isHighlighted: highlighted)
            }
            return WatchGroup(label: label, services: services)
        }
    }

    public var cast: [CastMember] {
        Array((detail?.cast ?? []).prefix(Self.maximumCast))
    }

    /// The letters shown for a cast member with no photograph, such as "KR".
    public static func initials(of name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        let letters = [words.first, words.count > 1 ? words.last : nil]
            .compactMap { $0?.first }
        return String(letters).uppercased()
    }

    // MARK: Buttons

    /// The way to watch that the main button opens: a service the household
    /// has first. `nil` when there is none to offer.
    public var watchOption: StreamingOption? {
        StreamingOptionChooser.primary(from: options, subscribedProviderIDs: subscribedProviderIDs)
    }

    /// The main button's label: "Watch on HBO Max" when the button opens
    /// the title itself, and "Go to Netflix" when it can only open the
    /// service's app at its home screen.
    public var watchButtonTitle: String? {
        watchOption.map { option in
            option.link.opensTitle
                ? "Watch on \(option.service.name)" : "Go to \(option.service.name)"
        }
    }

    private var trailerLink: WatchLink? {
        detail?.trailer.flatMap { allowList.trailerLink(youTubeKey: $0.youTubeKey) }
    }

    /// Whether the title has a trailer to play.
    public var hasTrailer: Bool { trailerLink != nil }

    /// The label of the button that toggles watched for an entry.
    public func watchedActionTitle(for entry: WatchlistEntry) -> String {
        entry.isWatched ? "Mark Unwatched" : "Mark Watched"
    }

    // MARK: Actions

    /// Adds the title to the watchlist. Adding one that is already there
    /// does nothing.
    public func add() {
        // TMDB's current name and poster, when they have arrived.
        errorMessage = WatchlistAddition.add(detail?.summary ?? title, to: store)
    }

    /// Marks an entry watched if it is unwatched, and the reverse.
    public func toggleWatched(_ entry: WatchlistEntry) {
        perform { try store.setWatched(!entry.isWatched, for: entry) }
    }

    /// Removes an entry from the list. The screen asks for confirmation
    /// first.
    ///
    /// - Returns: Whether it was removed.
    @discardableResult
    public func remove(_ entry: WatchlistEntry) -> Bool {
        perform { try store.remove(entry) }
    }

    /// Opens the title in the streaming app the main button names.
    public func watch() async {
        guard let option = watchOption else { return }
        await open(option.link)
    }

    /// Plays the trailer on YouTube.
    public func playTrailer() async {
        guard let link = trailerLink else { return }
        await open(link)
    }

    private func open(_ link: WatchLink) async {
        let outcome = await launcher.open(link)
        errorMessage = WatchLinkLauncher.message(for: outcome, service: link.service)
    }

    public func dismissError() {
        errorMessage = nil
    }

    @discardableResult
    private func perform(_ change: () throws -> Void) -> Bool {
        do {
            try change()
            errorMessage = nil
            return true
        } catch {
            errorMessage = "That change could not be saved. Try again."
            return false
        }
    }
}
