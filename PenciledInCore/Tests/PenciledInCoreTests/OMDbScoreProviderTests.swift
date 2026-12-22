import Foundation
import Testing

@testable import PenciledInCore

@Suite("OMDb scores")
struct OMDbScoreProviderTests {
    private static let matrixID = "tt0133093"

    // MARK: Request

    @Test("The request goes to OMDb over HTTPS with the key and the IMDb identifier")
    func request() async throws {
        let (provider, transport) = makeScoreProvider(body: try Fixture.omdb("movie"))
        _ = try await provider.scores(imdbID: Self.matrixID)

        let requests = await transport.requests
        let request = try #require(requests.first)
        #expect(requests.count == 1)
        #expect(request.httpMethod == "GET")
        #expect(request.url?.scheme == "https")
        #expect(request.url?.host() == "www.omdbapi.com")
        #expect(request.url?.path() == "/")
        #expect(try queryItems(of: request) == ["apikey": testOMDbKey, "i": Self.matrixID])
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test(
        "Anything that is not an IMDb identifier is never sent",
        arguments: [
            "", "603", "tt", "tt12", "TT0133093", "tt0133093&apikey=x", "tt0133093 ",
            "../tt0133093", "tt0133093#", "nm0000206",
        ])
    func invalidIdentifier(imdbID: String) async throws {
        let (provider, transport) = makeScoreProvider(body: try Fixture.omdb("movie"))
        #expect(try await provider.scores(imdbID: imdbID) == Scores.none)
        #expect(await transport.requests.isEmpty)
    }

    @Test("The provider's description and mirror do not reveal the key")
    func redacted() {
        let provider = OMDbScoreProvider(
            apiKey: testOMDbKey, transport: FakeHTTPTransport(.urlError(.timedOut)))
        var dumped = ""
        dump(provider, to: &dumped)
        for text in ["\(provider)", String(reflecting: provider), dumped] {
            #expect(!text.contains(testOMDbKey))
        }
    }

    // MARK: Real responses

    @Test("A movie has all three scores")
    func movie() async throws {
        let (provider, _) = makeScoreProvider(body: try Fixture.omdb("movie"))
        #expect(
            try await provider.scores(imdbID: Self.matrixID)
                == Scores(imdb: 8.7, rottenTomatoes: 83, metacritic: 73))
    }

    @Test("A series has the scores OMDb returned and no others")
    func series() async throws {
        let (provider, _) = makeScoreProvider(body: try Fixture.omdb("series"))
        let scores = try await provider.scores(imdbID: "tt0903747")
        #expect(scores == Scores(imdb: 9.5, rottenTomatoes: 96))
        #expect(scores.metacritic == nil)
    }

    @Test("A title OMDb does not know has no scores, and that is not an error")
    func notFound() async throws {
        let (provider, _) = makeScoreProvider(body: try Fixture.omdb("not-found"))
        #expect(try await provider.scores(imdbID: Self.matrixID) == Scores.none)
    }

    @Test("A rejected key is reported as such")
    func invalidKey() async throws {
        let (provider, _) = makeScoreProvider(status: 401, body: try Fixture.omdb("invalid-key"))
        await #expect(throws: ScoreProviderError.unauthorized) {
            try await provider.scores(imdbID: Self.matrixID)
        }
    }

    // MARK: Failures

    @Test(
        "An HTTP failure becomes a plain error, whatever the body says",
        arguments: [
            (401, ScoreProviderError.unauthorized), (403, .unauthorized), (404, .unavailable),
            (429, .unavailable), (500, .unavailable), (503, .unavailable), (204, .unavailable),
            (301, .unavailable),
        ])
    func httpFailure(status: Int, expected: ScoreProviderError) async throws {
        let (provider, _) = makeScoreProvider(status: status, body: try Fixture.omdb("movie"))
        await #expect(throws: expected) {
            try await provider.scores(imdbID: Self.matrixID)
        }
    }

    @Test("A network failure is reported without the URL, which contains the key")
    func networkFailure() async {
        let provider = OMDbScoreProvider(
            apiKey: testOMDbKey, transport: FakeHTTPTransport(.urlError(.notConnectedToInternet)))
        do {
            _ = try await provider.scores(imdbID: Self.matrixID)
            Issue.record("Expected an error")
        } catch {
            #expect(error as? ScoreProviderError == .unavailable)
            for text in ["\(error)", String(reflecting: error), error.localizedDescription] {
                #expect(!text.contains(testOMDbKey))
                #expect(!text.contains("omdbapi"))
            }
        }
    }

    @Test("Cancellation stays cancellation")
    func cancellation() async {
        for reply in [FakeHTTPTransport.Reply.cancellation, .urlError(.cancelled)] {
            let provider = OMDbScoreProvider(
                apiKey: testOMDbKey, transport: FakeHTTPTransport(reply))
            await #expect(throws: CancellationError.self) {
                try await provider.scores(imdbID: Self.matrixID)
            }
        }
    }

    // MARK: Malformed responses

    @Test(
        "An unusable body is rejected",
        arguments: [
            "", "null", "[]", "42", "\"True\"", "{}", "<html><body>Error</body></html>",
            #"{"Response": true}"#, #"{"Response": "Maybe"}"#, #"{"Response": null}"#,
            #"{"Ratings": []}"#, #"{"Response": "True""#,
        ])
    func unusableBody(body: String) async {
        let (provider, _) = makeScoreProvider(body: Data(body.utf8))
        await #expect(throws: ScoreProviderError.malformedResponse) {
            try await provider.scores(imdbID: Self.matrixID)
        }
    }

    @Test("A body that is not valid UTF-8 is rejected")
    func invalidUTF8() async {
        var body = Data(#"{"Response": "True", "Title": ""#.utf8)
        body.append(contentsOf: [0xFF, 0xFE])
        body.append(Data(#""}"#.utf8))
        let (provider, _) = makeScoreProvider(body: body)
        await #expect(throws: ScoreProviderError.malformedResponse) {
            try await provider.scores(imdbID: Self.matrixID)
        }
    }

    @Test("An oversized body is rejected")
    func oversized() async throws {
        let body = try json(["Response": "True", "Plot": String(repeating: "x", count: 300_000)])
        let (provider, _) = makeScoreProvider(body: body)
        await #expect(throws: ScoreProviderError.malformedResponse) {
            try await provider.scores(imdbID: Self.matrixID)
        }
    }

    private func scores(_ object: [String: Any]) async throws -> Scores {
        let (provider, _) = makeScoreProvider(body: try json(object))
        return try await provider.scores(imdbID: Self.matrixID)
    }

    @Test("A title with no ratings at all has no scores")
    func noRatings() async throws {
        #expect(try await scores(["Response": "True"]) == Scores.none)
        #expect(
            try await scores([
                "Response": "True", "Ratings": [Any](), "imdbRating": "N/A", "Metascore": "N/A",
            ]) == Scores.none)
    }

    @Test("Fields of the wrong type cost those fields, not the response")
    func wrongTypes() async throws {
        let result = try await scores([
            "Response": "True",
            "Ratings": "none",
            "imdbRating": 8.7,
            "Metascore": ["x": 1],
        ])
        #expect(result == Scores.none)
    }

    @Test("Bad entries in the ratings list are skipped; good ones are kept")
    func badEntries() async throws {
        let result = try await scores([
            "Response": "True",
            "Ratings": [
                42, "x", ["Source": "Rotten Tomatoes"], ["Value": "83%"],
                ["Source": 7, "Value": "83%"],
                ["Source": "Rotten Tomatoes", "Value": "83%"],
                ["Source": "Some Other Site", "Value": "99%"],
            ],
        ])
        #expect(result == Scores(rottenTomatoes: 83))
    }

    @Test("An oversized ratings list is read only up to a fixed number of entries")
    func oversizedRatingsList() async throws {
        let filler = Array(repeating: ["Source": "Some Other Site", "Value": "1%"], count: 2_000)
        let wanted = ["Source": "Rotten Tomatoes", "Value": "83%"]

        // A score past the limit is not reached.
        #expect(
            try await scores(["Response": "True", "Ratings": filler + [wanted]]) == Scores.none)
        // One inside it is still read.
        #expect(
            try await scores(["Response": "True", "Ratings": [wanted] + filler])
                == Scores(rottenTomatoes: 83))
    }

    @Test("A value in the wrong format or out of range is no score")
    func badValues() async throws {
        let result = try await scores([
            "Response": "True",
            "Ratings": [
                ["Source": "Internet Movie Database", "Value": "11.0/10"],
                ["Source": "Rotten Tomatoes", "Value": "150%"],
                ["Source": "Metacritic", "Value": "73 out of 100"],
            ],
            "imdbRating": "<script>", "Metascore": "9999",
        ])
        #expect(result == Scores.none)
    }

    @Test("The first usable value from a source wins")
    func duplicates() async throws {
        let result = try await scores([
            "Response": "True",
            "Ratings": [
                ["Source": "Rotten Tomatoes", "Value": "N/A"],
                ["Source": "Rotten Tomatoes", "Value": "83%"],
                ["Source": "Rotten Tomatoes", "Value": "12%"],
            ],
        ])
        #expect(result == Scores(rottenTomatoes: 83))
    }

    @Test("IMDb and Metacritic fall back to their own fields")
    func fallbackFields() async throws {
        let result = try await scores([
            "Response": "True", "Ratings": [Any](), "imdbRating": "8.7", "Metascore": "73",
        ])
        #expect(result == Scores(imdb: 8.7, metacritic: 73))
    }

    // MARK: Parsing

    @Test(
        "Each score format is matched whole",
        arguments: [
            ("8.7/10", 8.7), ("10/10", 10), ("0/10", 0), ("7/10", 7),
        ])
    func outOfTen(value: String, expected: Double) {
        #expect(OMDbResponse.outOfTen(value) == expected)
    }

    @Test(
        "Anything else is not a score",
        arguments: [
            "N/A", "", "8.7", "8.7/100", " 8.7/10", "8.7/10 ", "8,7/10", "-8.7/10", "8.75/10",
            "1e1/10", "٨.٧/10", "8.7/10\n", "abc",
        ])
    func notOutOfTen(value: String) {
        #expect(OMDbResponse.outOfTen(value) == nil)
    }

    @Test("Percentages and whole-number scores")
    func otherFormats() {
        #expect(OMDbResponse.percentage("83%") == 83)
        #expect(OMDbResponse.percentage("100%") == 100)
        #expect(OMDbResponse.percentage("83") == nil)
        #expect(OMDbResponse.percentage("83.5%") == nil)
        #expect(OMDbResponse.percentage("-3%") == nil)
        #expect(OMDbResponse.percentage("9999%") == nil)

        #expect(OMDbResponse.outOfHundred("73/100") == 73)
        #expect(OMDbResponse.outOfHundred("73") == nil)
        #expect(OMDbResponse.outOfHundred("73/10") == nil)

        #expect(OMDbResponse.decimal("8.7") == 8.7)
        #expect(OMDbResponse.decimal("N/A") == nil)
        #expect(OMDbResponse.decimal(nil) == nil)
        #expect(OMDbResponse.wholeNumber("73") == 73)
        #expect(OMDbResponse.wholeNumber("7.3") == nil)
        #expect(OMDbResponse.wholeNumber("N/A") == nil)
    }

    // MARK: Without a key

    @Test("Without a key, the provider reports the key as rejected")
    func unconfigured() async {
        await #expect(throws: ScoreProviderError.unauthorized) {
            try await UnconfiguredScoreProvider().scores(imdbID: Self.matrixID)
        }
    }
}
