import Foundation
import Testing

@testable import PenciledInCore

@Suite("Streaming Availability link provider")
struct StreamingAvailabilityLinkProviderTests {
    // MARK: The request

    @Test("A movie is asked for by TMDB ID, for the US, without episodes")
    func movieRequest() async throws {
        let (provider, transport) = makeLinkProvider(body: try Fixture.streaming("movie"))
        _ = try await provider.options(tmdbID: 603, mediaType: .movie)

        let requests = await transport.requests
        let request = try #require(requests.first)
        #expect(requests.count == 1)
        let url = try #require(request.url)
        #expect(url.scheme == "https")
        #expect(url.host() == "api.movieofthenight.com")
        #expect(url.path() == "/v4/shows/movie/603")
        #expect(request.httpMethod == "GET")
        #expect(
            try queryItems(of: request) == ["country": "us", "series_granularity": "show"])
    }

    @Test("A series is asked for as tv")
    func seriesRequest() async throws {
        let (provider, transport) = makeLinkProvider(body: try Fixture.streaming("series"))
        _ = try await provider.options(tmdbID: 1396, mediaType: .tv)
        #expect(await transport.requests.first?.url?.path() == "/v4/shows/tv/1396")
    }

    @Test("The key travels in a header and never in the URL")
    func keyInHeader() async throws {
        let (provider, transport) = makeLinkProvider(body: try Fixture.streaming("movie"))
        _ = try await provider.options(tmdbID: 603, mediaType: .movie)
        let request = try #require(await transport.requests.first)
        #expect(request.value(forHTTPHeaderField: "X-API-Key") == testStreamingKey)
        #expect(request.url?.absoluteString.contains(testStreamingKey) == false)
    }

    @Test("An impossible identifier makes no request")
    func impossibleID() async throws {
        let (provider, transport) = makeLinkProvider(body: try Fixture.streaming("movie"))
        #expect(try await provider.options(tmdbID: 0, mediaType: .movie).isEmpty)
        #expect(try await provider.options(tmdbID: -5, mediaType: .tv).isEmpty)
        #expect(await transport.requests.isEmpty)
    }

    @Test("The provider's descriptions do not contain the key")
    func redacted() {
        let provider = StreamingAvailabilityLinkProvider(
            apiKey: testStreamingKey, transport: FakeHTTPTransport(.urlError(.timedOut)))
        var dumped = ""
        dump(provider, to: &dumped)
        for text in ["\(provider)", String(reflecting: provider), dumped] {
            #expect(!text.contains(testStreamingKey))
        }
    }

    // MARK: Real responses

    @Test("A movie's options are those on known services, included ones first")
    func movie() async throws {
        let (provider, _) = makeLinkProvider(body: try Fixture.streaming("movie"))
        let options = try await provider.options(tmdbID: 603, mediaType: .movie)

        // Plex and Fandango are not known services and are dropped.
        #expect(
            options.map { "\($0.service.id) \($0.access.rawValue)" } == [
                "plutotv free", "apple rent", "prime rent", "prime buy", "apple buy",
            ])
        #expect(
            options.map { $0.link.titleURL?.absoluteString } == [
                "https://pluto.tv/us/movies/6002532ace98800013ebd5fe/",
                "https://tv.apple.com/us/movie/the-matrix/umc.cmc.af8k9kcq9r1s1qmmdxpq4itn",
                "https://www.amazon.com/gp/video/detail/0SC64NC24QA7M9AFWBEK87WWS0",
                "https://www.amazon.com/gp/video/detail/0SC64NC24QA7M9AFWBEK87WWS0",
                "https://tv.apple.com/us/movie/the-matrix/umc.cmc.af8k9kcq9r1s1qmmdxpq4itn",
            ])
        #expect(options.first?.service.name == "Pluto TV")
    }

    @Test("A series lists each service and kind of access once")
    func series() async throws {
        let (provider, _) = makeLinkProvider(body: try Fixture.streaming("series"))
        let options = try await provider.options(tmdbID: 1396, mediaType: .tv)
        #expect(
            options.map { "\($0.service.id) \($0.access.rawValue)" } == [
                "netflix subscription", "prime buy", "apple buy",
            ])
        #expect(
            options.first?.link.titleURL?.absoluteString
                == "https://www.netflix.com/title/70143836")
        #expect(options.first?.link.homeURL.absoluteString == "nflx://")
    }

    @Test("Every link from a real response is one the allow-list permits")
    func realLinksPermitted() async throws {
        let allowList = StandardLinkAllowList()
        for (name, id, type) in [("movie", 603, MediaType.movie), ("series", 1396, .tv)] {
            let (provider, _) = makeLinkProvider(body: try Fixture.streaming(name))
            for option in try await provider.options(tmdbID: id, mediaType: type) {
                #expect(allowList.permits(try #require(option.link.titleURL)))
                #expect(allowList.permits(option.link.homeURL))
                #expect(option.link.titleURL?.query() == nil)
            }
        }
    }

    // MARK: Statuses

    @Test("A title the service does not know has nowhere to watch")
    func notFound() async throws {
        let (provider, _) = makeLinkProvider(
            status: 404, body: try Fixture.streaming("not-found"))
        #expect(try await provider.options(tmdbID: 999_999_999, mediaType: .movie).isEmpty)
    }

    @Test("A rejected key is reported as unauthorized, without the service's message")
    func invalidKey() async throws {
        let (provider, _) = makeLinkProvider(
            status: 401, body: try Fixture.streaming("invalid-key"))
        do {
            _ = try await provider.options(tmdbID: 603, mediaType: .movie)
            Issue.record("Expected an error")
        } catch {
            #expect(error as? StreamingLinkError == .unauthorized)
            for text in ["\(error)", String(reflecting: error), error.localizedDescription] {
                #expect(!text.contains("movieofthenight"))
                #expect(!text.contains(testStreamingKey))
            }
        }
    }

    @Test(
        "Any other status is reported as unavailable",
        arguments: [204, 301, 400, 402, 429, 500, 503])
    func otherStatus(status: Int) async throws {
        let (provider, _) = makeLinkProvider(status: status, body: try Fixture.streaming("movie"))
        await #expect(throws: StreamingLinkError.unavailable) {
            try await provider.options(tmdbID: 603, mediaType: .movie)
        }
    }

    @Test("A network failure is reported as unavailable, with nothing from the network")
    func networkFailure() async {
        let provider = StreamingAvailabilityLinkProvider(
            apiKey: testStreamingKey, transport: FakeHTTPTransport(.urlError(.timedOut)))
        do {
            _ = try await provider.options(tmdbID: 603, mediaType: .movie)
            Issue.record("Expected an error")
        } catch {
            #expect(error as? StreamingLinkError == .unavailable)
            for text in ["\(error)", String(reflecting: error), error.localizedDescription] {
                #expect(!text.contains(testStreamingKey))
                #expect(!text.contains("movieofthenight"))
            }
        }
    }

    @Test("Cancellation stays cancellation")
    func cancellation() async {
        for reply in [FakeHTTPTransport.Reply.cancellation, .urlError(.cancelled)] {
            let provider = StreamingAvailabilityLinkProvider(
                apiKey: testStreamingKey, transport: FakeHTTPTransport(reply))
            await #expect(throws: CancellationError.self) {
                try await provider.options(tmdbID: 603, mediaType: .movie)
            }
        }
    }

    // MARK: Malformed responses

    @Test("A body that is not the documented shape is discarded")
    func malformedBodies() async throws {
        let bodies: [Data] = [
            Data(),
            Data("not json".utf8),
            Data("<html><body>Sign in</body></html>".utf8),
            try json([]),
            try json("movie/603"),
            try json(["streamingOptions": ["us": []]]),
            try json(["tmdbId": 603, "streamingOptions": ["us": []]]),
            try json(["tmdbId": NSNull()]),
            // Not valid UTF-8.
            Data([0x7B, 0x22, 0xFF, 0xFE, 0x22, 0x7D]),
        ]
        for body in bodies {
            let (provider, _) = makeLinkProvider(body: body)
            await #expect(throws: StreamingLinkError.malformedResponse) {
                try await provider.options(tmdbID: 603, mediaType: .movie)
            }
        }
    }

    @Test(
        "An answer about another title is discarded",
        arguments: ["movie/604", "tv/603", "movie/603/extra", "603", "", "MOVIE/603"])
    func wrongTitle(tmdbID: String) async throws {
        let body = try showBody(
            tmdbID: tmdbID,
            options: [optionJSON(link: "https://www.netflix.com/title/1")])
        let (provider, _) = makeLinkProvider(body: body)
        await #expect(throws: StreamingLinkError.malformedResponse) {
            try await provider.options(tmdbID: 603, mediaType: .movie)
        }
    }

    @Test("An over-long body is discarded")
    func oversized() async throws {
        let filler = String(repeating: "a", count: ResponseLimits.bodyBytes)
        let body = try json(["tmdbId": "movie/603", "title": filler])
        let (provider, _) = makeLinkProvider(body: body)
        await #expect(throws: StreamingLinkError.malformedResponse) {
            try await provider.options(tmdbID: 603, mediaType: .movie)
        }
    }

    @Test("A title with no options, or options of the wrong shape, has nowhere to watch")
    func noOptions() async throws {
        let bodies: [Data] = [
            try json(["tmdbId": "movie/603"]),
            try json(["tmdbId": "movie/603", "streamingOptions": [:] as [String: Any]]),
            try json(["tmdbId": "movie/603", "streamingOptions": "none"]),
            try json(["tmdbId": "movie/603", "streamingOptions": ["us": "none"]]),
            // Another country's options are not read.
            try json([
                "tmdbId": "movie/603",
                "streamingOptions": [
                    "gb": [optionJSON(link: "https://www.netflix.com/title/1")]
                ],
            ]),
        ]
        for body in bodies {
            let (provider, _) = makeLinkProvider(body: body)
            #expect(try await provider.options(tmdbID: 603, mediaType: .movie).isEmpty)
        }
    }

    @Test("A malformed option is skipped and the rest are kept")
    func malformedOptionsSkipped() async throws {
        let body = try showBody(options: [
            "netflix",
            42,
            NSNull(),
            ["type": "subscription"],
            optionJSON(service: 7),
            optionJSON(type: 7),
            optionJSON(service: "hulu", type: "lease"),
            optionJSON(service: "unknown-service", link: "https://www.netflix.com/title/1"),
            optionJSON(service: "disney", link: "https://www.disneyplus.com/movies/soul/77zl"),
        ])
        let (provider, _) = makeLinkProvider(body: body)
        let options = try await provider.options(tmdbID: 603, mediaType: .movie)
        #expect(options.map(\.service.id) == ["disney"])
    }

    @Test("A hostile link is never passed on; the service's app is offered instead")
    func hostileLinks() async throws {
        let links: [Any] = [
            "javascript:alert(1)", "file:///etc/passwd", "https://evil.example/title/1",
            "https://www.netflix.com.evil.example/title/1", "nflx://evil", 42, ["a"],
            NSNull(), "",
        ]
        for link in links {
            let (provider, _) = makeLinkProvider(
                body: try showBody(options: [optionJSON(link: link)]))
            let options = try await provider.options(tmdbID: 603, mediaType: .movie)
            #expect(options.count == 1)
            #expect(options.first?.link.titleURL == nil, "Passed on \(link)")
            #expect(options.first?.link.homeURL.absoluteString == "nflx://")
        }
    }

    @Test("A service cannot borrow another service's link")
    func crossService() async throws {
        let body = try showBody(options: [
            optionJSON(service: "hulu", link: "https://www.netflix.com/title/1")
        ])
        let (provider, _) = makeLinkProvider(body: body)
        let options = try await provider.options(tmdbID: 603, mediaType: .movie)
        #expect(options.first?.link.titleURL == nil)
        #expect(options.first?.link.homeURL.absoluteString == "hulu://")
    }

    @Test("No more than a fixed number of options is read")
    func optionCap() async throws {
        let many = (0..<5_000).map { _ in optionJSON(service: "plex") } + [optionJSON()]
        let (provider, _) = makeLinkProvider(body: try showBody(options: many))
        #expect(try await provider.options(tmdbID: 603, mediaType: .movie).isEmpty)
    }
}

@Suite("Unconfigured link provider")
struct UnconfiguredStreamingLinkProviderTests {
    @Test("Without a key every request is refused")
    func refuses() async {
        await #expect(throws: StreamingLinkError.unauthorized) {
            try await UnconfiguredStreamingLinkProvider().options(tmdbID: 603, mediaType: .movie)
        }
    }
}

@Suite("Choosing the main way to watch")
struct StreamingOptionChooserTests {
    @Test("A service the household has comes first")
    func subscribedFirst() throws {
        let options = [
            try sampleOption("netflix", .subscription), try sampleOption("hulu", .subscription),
            try sampleOption("prime", .rent),
        ]
        let chosen = StreamingOptionChooser.primary(from: options, subscribedProviderIDs: [15])
        #expect(chosen?.service.id == "hulu")
    }

    @Test("Renting on a service the household has does not beat watching free elsewhere")
    func includedBeatsPaid() throws {
        let options = [try sampleOption("plutotv", .free), try sampleOption("prime", .rent)]
        let chosen = StreamingOptionChooser.primary(from: options, subscribedProviderIDs: [9])
        #expect(chosen?.service.id == "plutotv")
    }

    @Test("With no service of theirs, the first included option is chosen")
    func firstIncluded() throws {
        let options = [
            try sampleOption("prime", .rent), try sampleOption("netflix", .subscription),
        ]
        let chosen = StreamingOptionChooser.primary(from: options, subscribedProviderIDs: [])
        #expect(chosen?.service.id == "netflix")
    }

    @Test("With only paid options, the first is chosen")
    func paidOnly() throws {
        let options = [try sampleOption("apple", .rent), try sampleOption("prime", .buy)]
        let chosen = StreamingOptionChooser.primary(from: options, subscribedProviderIDs: [8])
        #expect(chosen?.service.id == "apple")
    }

    @Test("No options, no choice")
    func empty() {
        #expect(StreamingOptionChooser.primary(from: [], subscribedProviderIDs: [8]) == nil)
    }
}

@Suite("Cached link provider")
struct CachedStreamingLinkProviderTests {
    let clock = SendableClock()

    func makeCache(_ fake: FakeStreamingLinkProvider) -> CachedStreamingLinkProvider {
        CachedStreamingLinkProvider(provider: fake, now: { [clock] in clock.now })
    }

    @Test("A second visit to a title costs no request")
    func cached() async throws {
        let netflix = try sampleOption("netflix", .subscription)
        let fake = FakeStreamingLinkProvider(["movie/603": [netflix]])
        let cache = makeCache(fake)

        #expect(try await cache.options(tmdbID: 603, mediaType: .movie) == [netflix])
        clock.advance(by: 23 * 60 * 60)
        #expect(try await cache.options(tmdbID: 603, mediaType: .movie) == [netflix])
        #expect(await fake.requests == ["movie/603"])
    }

    @Test("An empty answer is remembered too")
    func emptyCached() async throws {
        let fake = FakeStreamingLinkProvider()
        let cache = makeCache(fake)
        _ = try await cache.options(tmdbID: 603, mediaType: .movie)
        _ = try await cache.options(tmdbID: 603, mediaType: .movie)
        #expect(await fake.requests.count == 1)
    }

    @Test("A movie and a show with the same number are different titles")
    func separateTypes() async throws {
        let fake = FakeStreamingLinkProvider()
        let cache = makeCache(fake)
        _ = try await cache.options(tmdbID: 603, mediaType: .movie)
        _ = try await cache.options(tmdbID: 603, mediaType: .tv)
        #expect(await fake.requests == ["movie/603", "tv/603"])
    }

    @Test("After a day the options are fetched again")
    func expires() async throws {
        let fake = FakeStreamingLinkProvider()
        let cache = makeCache(fake)
        _ = try await cache.options(tmdbID: 603, mediaType: .movie)
        clock.advance(by: CachedStreamingLinkProvider.lifetime)
        _ = try await cache.options(tmdbID: 603, mediaType: .movie)
        #expect(await fake.requests.count == 2)
    }

    @Test("A failure is not remembered")
    func failureNotCached() async throws {
        let fake = FakeStreamingLinkProvider()
        let cache = makeCache(fake)
        await fake.fail()
        await #expect(throws: StreamingLinkError.unavailable) {
            try await cache.options(tmdbID: 603, mediaType: .movie)
        }
        await fake.stopFailing()
        #expect(try await cache.options(tmdbID: 603, mediaType: .movie).isEmpty)
        #expect(await fake.requests.count == 2)
    }

    @Test("Two requests for the same title at once share one fetch")
    func sharedFetch() async throws {
        let fake = FakeStreamingLinkProvider()
        let cache = makeCache(fake)
        async let first = cache.options(tmdbID: 603, mediaType: .movie)
        async let second = cache.options(tmdbID: 603, mediaType: .movie)
        _ = try await (first, second)
        #expect(await fake.requests.count == 1)
    }

    @Test("The cache holds a limited number of titles")
    func capacity() async throws {
        let fake = FakeStreamingLinkProvider()
        let cache = makeCache(fake)
        for id in 1...(CachedStreamingLinkProvider.capacity + 1) {
            _ = try await cache.options(tmdbID: id, mediaType: .movie)
            clock.advance(by: 1)
        }
        // The oldest was dropped to make room; the newest is still held.
        _ = try await cache.options(
            tmdbID: CachedStreamingLinkProvider.capacity + 1, mediaType: .movie)
        #expect(await fake.requests.count == CachedStreamingLinkProvider.capacity + 1)
        _ = try await cache.options(tmdbID: 1, mediaType: .movie)
        #expect(await fake.requests.count == CachedStreamingLinkProvider.capacity + 2)
    }
}

@Suite("Watch link launcher")
@MainActor
struct WatchLinkLauncherTests {
    let allowList = StandardLinkAllowList()

    func netflixLink() throws -> WatchLink {
        try #require(
            allowList.watchLink(
                serviceID: "netflix", receivedLink: "https://www.netflix.com/title/70143836"))
    }

    @Test("The title link is tried first, and nothing else when it opens")
    func opensTitle() async throws {
        let opener = FakeLinkOpener()
        let outcome = await WatchLinkLauncher(opener: opener).open(try netflixLink())
        #expect(outcome == .openedTitle)
        #expect(opener.opened.map(\.absoluteString) == ["https://www.netflix.com/title/70143836"])
    }

    @Test("When the title link cannot be opened, the app's home is opened")
    func fallsBack() async throws {
        let opener = FakeLinkOpener { $0.scheme == "nflx" }
        let outcome = await WatchLinkLauncher(opener: opener).open(try netflixLink())
        #expect(outcome == .openedApp)
        #expect(
            opener.opened.map(\.absoluteString) == [
                "https://www.netflix.com/title/70143836", "nflx://",
            ])
    }

    @Test("With no title link, the app's home is opened")
    func homeOnly() async throws {
        let opener = FakeLinkOpener()
        let link = try #require(allowList.watchLink(serviceID: "netflix", receivedLink: nil))
        #expect(await WatchLinkLauncher(opener: opener).open(link) == .openedApp)
        #expect(opener.opened.map(\.absoluteString) == ["nflx://"])
    }

    @Test("When nothing can be opened, the viewer is told which app to check")
    func fails() async throws {
        let opener = FakeLinkOpener { _ in false }
        let link = try netflixLink()
        let outcome = await WatchLinkLauncher(opener: opener).open(link)
        #expect(outcome == .failed)
        #expect(opener.opened.count == 2)
        #expect(
            WatchLinkLauncher.message(for: outcome, service: link.service)
                == "Netflix could not be opened. Check that its app is installed.")
        #expect(WatchLinkLauncher.message(for: .openedTitle, service: link.service) == nil)
        #expect(WatchLinkLauncher.message(for: .openedApp, service: link.service) == nil)
    }

    @Test(
        "A link the allow-list would not make never reaches the system",
        arguments: [
            "https://evil.example/", "javascript:alert(1)", "file:///etc/passwd",
            "https://www.netflix.com.evil.example/title/1", "https://www.netflix.com/title/1?x=1",
        ])
    func refusesForeignLinks(text: String) async throws {
        // Built directly, as only code inside the package can, to stand for a
        // link that somehow skipped the allow-list.
        let netflix = try #require(allowList.service(id: "netflix"))
        let foreign = try #require(URL(string: text))
        let opener = FakeLinkOpener()
        let launcher = WatchLinkLauncher(opener: opener)

        let both = WatchLink(service: netflix, titleURL: foreign, homeURL: foreign)
        #expect(await launcher.open(both) == .failed)
        #expect(opener.opened.isEmpty)

        let titleOnly = WatchLink(
            service: netflix, titleURL: foreign, homeURL: try #require(URL(string: "nflx://")))
        #expect(await launcher.open(titleOnly) == .openedApp)
        #expect(opener.opened.map(\.absoluteString) == ["nflx://"])
    }
}
