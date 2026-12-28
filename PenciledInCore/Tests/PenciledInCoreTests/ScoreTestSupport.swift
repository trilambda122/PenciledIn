import Foundation
import Synchronization

@testable import PenciledInCore

/// A made-up key. A real key must never appear in a test.
let testOMDbKey = "omdb-test-key"

/// An OMDb provider whose every request gets the given answer.
func makeScoreProvider(
    status: Int = 200,
    body: Data
) -> (provider: OMDbScoreProvider, transport: FakeHTTPTransport) {
    let transport = FakeHTTPTransport(.response(status: status, body: body))
    return (OMDbScoreProvider(apiKey: testOMDbKey, transport: transport), transport)
}

/// A score provider that answers from a table and records what was asked.
actor FakeScoreProvider: ScoreProvider {
    private var scoresByIMDbID: [String: Scores]
    private var isFailing = false
    private(set) var requests: [String] = []

    init(_ scores: [String: Scores] = [:]) {
        self.scoresByIMDbID = scores
    }

    func fail() { isFailing = true }
    func stopFailing() { isFailing = false }
    func setScores(_ scores: Scores, for imdbID: String) { scoresByIMDbID[imdbID] = scores }

    func scores(imdbID: String) async throws -> Scores {
        requests.append(imdbID)
        await Task.yield()
        if isFailing {
            throw ScoreProviderError.unavailable
        }
        return scoresByIMDbID[imdbID] ?? .none
    }
}

/// A catalog that only knows IMDb identifiers, and records lookups.
actor FakeIdentifierCatalog: TitleCatalog {
    private let imdbIDs: [String: String]
    private var isFailing = false
    private(set) var lookups: [String] = []

    init(_ imdbIDs: [String: String] = [:]) {
        self.imdbIDs = imdbIDs
    }

    func fail() { isFailing = true }
    func stopFailing() { isFailing = false }

    func imdbID(tmdbID: Int, mediaType: MediaType) async throws -> String? {
        let key = "\(mediaType.rawValue)/\(tmdbID)"
        lookups.append(key)
        await Task.yield()
        if isFailing {
            throw TitleCatalogError.unavailable
        }
        return imdbIDs[key]
    }

    func search(_ query: String) async throws -> [TitleSummary] { [] }
    func trendingThisWeek() async throws -> [TitleSummary] { [] }
    func popularOnStreaming(providerIDs: Set<Int>) async throws -> [TitleSummary] { [] }
    func topRated(
        _ mediaType: MediaType, genre: Genre, in decade: Decade, providerIDs: Set<Int>
    ) async throws -> [TitleSummary] { [] }
    func nowPlaying() async throws -> [TitleSummary] { [] }
    func upcoming() async throws -> [TitleSummary] { [] }
    func detail(tmdbID: Int, mediaType: MediaType) async throws -> TitleDetail {
        throw TitleCatalogError.notFound
    }
    func availability(tmdbID: Int, mediaType: MediaType) async throws -> WatchAvailability {
        .none
    }
}

/// A score source for the view model tests: a table, a record of what was
/// asked, and a switch to make it fail.
actor FakeTitleScoreSource: TitleScoreSource {
    private let scoresByTitleID: [String: Scores]
    private var isFailing = false
    private(set) var requests: [String] = []

    init(_ scores: [String: Scores] = [:]) {
        self.scoresByTitleID = scores
    }

    func fail() { isFailing = true }
    func stopFailing() { isFailing = false }

    func scores(tmdbID: Int, mediaType: MediaType) async -> Scores? {
        let key = "\(mediaType.rawValue)/\(tmdbID)"
        requests.append(key)
        await Task.yield()
        return isFailing ? nil : (scoresByTitleID[key] ?? Scores.none)
    }
}

/// A clock a `@Sendable` closure can read.
final class SendableClock: Sendable {
    private let moment = Mutex(Date(timeIntervalSince1970: 1_800_000_000))

    var now: Date { moment.withLock { $0 } }

    func advance(by seconds: TimeInterval) {
        moment.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

enum SampleScores {
    static let matrix = Scores(imdb: 8.7, rottenTomatoes: 83, metacritic: 73)
    static let breakingBad = Scores(imdb: 9.5, rottenTomatoes: 96)
}
