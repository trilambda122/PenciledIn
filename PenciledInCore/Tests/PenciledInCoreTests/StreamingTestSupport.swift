import Foundation
import Testing

@testable import PenciledInCore

/// A made-up key. A real key must never appear in a test.
let testStreamingKey = "streaming-test-key"

/// A streaming link provider whose every request gets the given answer.
func makeLinkProvider(
    status: Int = 200,
    body: Data
) -> (provider: StreamingAvailabilityLinkProvider, transport: FakeHTTPTransport) {
    let transport = FakeHTTPTransport(.response(status: status, body: body))
    return (
        StreamingAvailabilityLinkProvider(apiKey: testStreamingKey, transport: transport),
        transport
    )
}

/// A `/shows` response for The Matrix with the given options.
func showBody(tmdbID: Any = "movie/603", options: [Any]) throws -> Data {
    try json(["tmdbId": tmdbID, "streamingOptions": ["us": options]])
}

/// One option as the service sends it.
func optionJSON(service: Any = "netflix", type: Any = "subscription", link: Any? = nil)
    -> [String: Any]
{
    var option: [String: Any] = ["service": ["id": service], "type": type]
    if let link { option["link"] = link }
    return option
}

/// A checked option on a known service, for tests of what happens after the
/// allow-list.
func sampleOption(
    _ serviceID: String, _ access: StreamingAccess, link: String? = nil
) throws -> StreamingOption {
    let watchLink = try #require(
        StandardLinkAllowList().watchLink(serviceID: serviceID, receivedLink: link))
    return StreamingOption(access: access, link: watchLink)
}

/// A link provider that answers from a table, counts requests, and can fail.
actor FakeStreamingLinkProvider: StreamingLinkProvider {
    private let optionsByTitleID: [String: [StreamingOption]]
    private var isFailing = false
    private(set) var requests: [String] = []

    init(_ options: [String: [StreamingOption]] = [:]) {
        self.optionsByTitleID = options
    }

    func fail() { isFailing = true }
    func stopFailing() { isFailing = false }

    func options(tmdbID: Int, mediaType: MediaType) async throws -> [StreamingOption] {
        let key = "\(mediaType.rawValue)/\(tmdbID)"
        requests.append(key)
        await Task.yield()
        if isFailing { throw StreamingLinkError.unavailable }
        return optionsByTitleID[key] ?? []
    }
}

/// Stands in for the system: records what it was asked to open and says
/// whether each could be opened.
@MainActor
final class FakeLinkOpener: LinkOpener {
    private(set) var opened: [URL] = []
    private let canOpen: (URL) -> Bool

    init(canOpen: @escaping (URL) -> Bool = { _ in true }) {
        self.canOpen = canOpen
    }

    func open(_ url: URL) async -> Bool {
        opened.append(url)
        return canOpen(url)
    }
}
