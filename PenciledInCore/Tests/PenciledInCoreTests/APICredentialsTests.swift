import Foundation
import Testing

@testable import PenciledInCore

/// These tests use short made-up values. A real key must never appear in a test.
@Suite("API credentials")
struct APICredentialsTests {
    private let complete: [String: Any] = [
        "TMDBReadToken": "tmdb-test-value",
        "OMDbAPIKey": "omdb-test-value",
        "StreamingAvailabilityKey": "streaming-test-value",
    ]

    @Test("All three keys are read from the Info.plist dictionary")
    func readsAllKeys() throws {
        let credentials = try APICredentials(infoDictionary: complete)

        #expect(credentials.tmdbReadToken == "tmdb-test-value")
        #expect(credentials.omdbAPIKey == "omdb-test-value")
        #expect(credentials.streamingAvailabilityKey == "streaming-test-value")
    }

    @Test("Whitespace around a key is removed")
    func trimsWhitespace() throws {
        var info = complete
        info["OMDbAPIKey"] = "  omdb-test-value \n"

        #expect(try APICredentials(infoDictionary: info).omdbAPIKey == "omdb-test-value")
    }

    @Test("An empty dictionary reports every key as missing")
    func reportsAllMissing() {
        #expect(
            throws: APICredentialsError.missing(infoKeys: [
                "TMDBReadToken", "OMDbAPIKey", "StreamingAvailabilityKey",
            ])
        ) {
            try APICredentials(infoDictionary: [:])
        }
    }

    @Test(
        "A key that is empty, unexpanded, or not a string is reported as missing",
        arguments: ["", "   ", "$(OMDB_API_KEY)"])
    func reportsUnusableValue(value: String) {
        var info = complete
        info["OMDbAPIKey"] = value

        #expect(throws: APICredentialsError.missing(infoKeys: ["OMDbAPIKey"])) {
            try APICredentials(infoDictionary: info)
        }
    }

    @Test("A key of the wrong type is reported as missing")
    func reportsWrongType() {
        var info = complete
        info["TMDBReadToken"] = 12345

        #expect(throws: APICredentialsError.missing(infoKeys: ["TMDBReadToken"])) {
            try APICredentials(infoDictionary: info)
        }
    }

    @Test("A bundle without the keys reports them as missing instead of crashing")
    func bundleWithoutKeys() {
        #expect(throws: APICredentialsError.self) {
            try APICredentials(bundle: Bundle(for: BundleAnchor.self))
        }
    }

    @Test("No description, interpolation, or dump of the credentials reveals a key")
    func descriptionsAreRedacted() throws {
        let credentials = try APICredentials(infoDictionary: complete)
        var dumped = ""
        dump(credentials, to: &dumped)
        let outputs = [
            "\(credentials)",
            String(describing: credentials),
            String(reflecting: credentials),
            dumped,
            "\(Optional(credentials) as Any)",
            "\([credentials])",
        ]

        for output in outputs {
            #expect(!output.contains("test-value"), "leaked in: \(output)")
        }
    }

    @Test("The missing-key error names Info.plist keys, never values")
    func errorDoesNotRevealValues() {
        var info = complete
        info["OMDbAPIKey"] = ""

        do {
            _ = try APICredentials(infoDictionary: info)
            Issue.record("Expected the missing-key error")
        } catch {
            #expect(!"\(error)".contains("test-value"))
        }
    }
}

private final class BundleAnchor {}
