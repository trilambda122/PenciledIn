import Foundation
import Testing

@testable import PenciledInCore

@Suite("Link allow-list")
struct LinkAllowListTests {
    let allowList = StandardLinkAllowList()

    // MARK: Accepted

    @Test(
        "A service's own title link is accepted and rebuilt",
        arguments: [
            ("netflix", "https://www.netflix.com/title/70143836"),
            ("netflix", "https://www.netflix.com/watch/70143836"),
            ("prime", "https://www.amazon.com/gp/video/detail/0SC64NC24QA7M9AFWBEK87WWS0"),
            ("prime", "https://www.primevideo.com/detail/0SC64NC24QA7M9AFWBEK87WWS0"),
            ("apple", "https://tv.apple.com/us/movie/the-matrix/umc.cmc.af8k9kcq9r1s1qmmdxpq4itn"),
            ("plutotv", "https://pluto.tv/us/movies/6002532ace98800013ebd5fe/"),
            ("disney", "https://www.disneyplus.com/movies/soul/77zlWrb9vRYp"),
            ("hulu", "https://www.hulu.com/series/the-bear-05eb6a8e"),
        ])
    func accepted(serviceID: String, link: String) throws {
        let watchLink = try #require(allowList.watchLink(serviceID: serviceID, receivedLink: link))
        #expect(watchLink.titleURL?.absoluteString == link)
        #expect(watchLink.service.id == serviceID)
    }

    @Test("The query and fragment of a received link are dropped")
    func queryDropped() throws {
        let prime = try #require(
            allowList.watchLink(
                serviceID: "prime",
                receivedLink: "https://www.amazon.com/gp/video/detail/0SC64NC24Q?ref_=atv_dp#top"))
        #expect(
            prime.titleURL?.absoluteString == "https://www.amazon.com/gp/video/detail/0SC64NC24Q")

        let netflix = try #require(
            allowList.watchLink(
                serviceID: "netflix",
                receivedLink: "https://www.netflix.com/title/1?next=https://evil.example/"))
        #expect(netflix.titleURL?.absoluteString == "https://www.netflix.com/title/1")
    }

    @Test("Scheme and host are matched without regard to case and rebuilt in lowercase")
    func caseInsensitive() throws {
        let link = try #require(
            allowList.watchLink(
                serviceID: "netflix", receivedLink: "HTTPS://WWW.NETFLIX.COM/title/70143836"))
        #expect(link.titleURL?.absoluteString == "https://www.netflix.com/title/70143836")
    }

    // MARK: Rejected

    static let rejectedLinks: [(String, String)] = [
        ("an insecure scheme", "http://www.netflix.com/title/1"),
        ("an unknown scheme", "nflx://www.netflix.com/title/1"),
        ("another unknown scheme", "ftp://www.netflix.com/title/1"),
        ("a javascript URL", "javascript:alert(1)"),
        ("a javascript URL dressed as a path", "javascript://www.netflix.com/title/1"),
        ("a file URL", "file:///etc/passwd"),
        ("a file URL with a known host", "file://www.netflix.com/title/1"),
        ("a data URL", "data:text/html,hello"),
        ("an unknown host", "https://evil.example/title/1"),
        ("a look-alike host with a suffix", "https://www.netflix.com.evil.example/title/1"),
        ("a look-alike host with a prefix", "https://evilwww.netflix.com/title/1"),
        ("a look-alike host with a swapped letter", "https://www.netfIix.com/title/1"),
        ("a look-alike host in another alphabet", "https://www.n\u{0435}tflix.com/title/1"),
        ("a look-alike host in punycode", "https://www.xn--ntflix-6of.com/title/1"),
        ("the bare domain", "https://netflix.com/title/1"),
        ("another subdomain", "https://help.netflix.com/title/1"),
        ("a host with a trailing dot", "https://www.netflix.com./title/1"),
        ("a known host used as a user name", "https://www.netflix.com@evil.example/title/1"),
        ("a user name and password", "https://user:secret@www.netflix.com/title/1"),
        ("a port", "https://www.netflix.com:8443/title/1"),
        ("a backslash", "https://www.netflix.com\\@evil.example/title/1"),
        ("a path that climbs", "https://www.netflix.com/title/../login"),
        ("an escaped path that climbs", "https://www.netflix.com/title/%2e%2e/login"),
        ("any percent escape", "https://www.netflix.com/title/1%00"),
        ("a doubled slash", "https://www.netflix.com//evil.example/title/1"),
        ("a path outside the service's title pages", "https://www.netflix.com/browse"),
        ("a path that only resembles a title page", "https://www.netflix.com/titles/1"),
        ("no path", "https://www.netflix.com"),
        ("an empty path", "https://www.netflix.com/"),
        ("a space", "https://www.netflix.com/title/1 2"),
        ("a line break", "https://www.netflix.com/title/1\nhttps://evil.example/"),
        ("a leading space", " https://www.netflix.com/title/1"),
        ("no scheme", "//www.netflix.com/title/1"),
        ("a bare host", "www.netflix.com/title/1"),
        ("an empty string", ""),
        ("another service's link", "https://www.hulu.com/series/the-bear"),
        (
            "an over-long link",
            "https://www.netflix.com/title/" + String(repeating: "1", count: 500)
        ),
    ]

    @Test("A link is refused when it has", arguments: rejectedLinks)
    func rejected(what: String, link: String) throws {
        // The service is known, so the app's home is still offered, but the
        // received link is not.
        let watchLink = try #require(allowList.watchLink(serviceID: "netflix", receivedLink: link))
        #expect(watchLink.titleURL == nil, "Accepted \(what)")
        #expect(watchLink.homeURL.absoluteString == "nflx://")
    }

    @Test("A shop page on amazon.com is not a video link")
    func amazonShop() throws {
        for link in [
            "https://www.amazon.com/dp/B000000000", "https://www.amazon.com/gp/cart/view.html",
            "https://www.amazon.com/ap/signin", "https://smile.amazon.com/gp/video/detail/1",
        ] {
            let watchLink = try #require(
                allowList.watchLink(serviceID: "prime", receivedLink: link))
            #expect(watchLink.titleURL == nil, "Accepted \(link)")
        }
    }

    @Test("A missing link leaves the app's home")
    func missingLink() throws {
        let link = try #require(allowList.watchLink(serviceID: "hulu", receivedLink: nil))
        #expect(link.titleURL == nil)
        #expect(link.homeURL.absoluteString == "hulu://")
    }

    @Test("A link opens the title only with a title link, on an app that accepts one")
    func opensTitle() throws {
        let hbo = try #require(
            allowList.watchLink(
                serviceID: "hbo", receivedLink: "https://play.max.com/movie/abc"))
        #expect(hbo.opensTitle)

        let noLink = try #require(allowList.watchLink(serviceID: "hbo", receivedLink: nil))
        #expect(!noLink.opensTitle)

        // Netflix on Apple TV opens at its home screen whatever it is sent.
        let netflix = try #require(
            allowList.watchLink(
                serviceID: "netflix", receivedLink: "https://www.netflix.com/title/20557937"))
        #expect(netflix.titleURL != nil)
        #expect(!netflix.opensTitle)
    }

    @Test(
        "An unknown service gets no link at all",
        arguments: ["plex", "fandango", "", "Netflix", "netflix ", "evil"])
    func unknownService(id: String) {
        #expect(allowList.service(id: id) == nil)
        #expect(
            allowList.watchLink(
                serviceID: id, receivedLink: "https://www.netflix.com/title/1") == nil)
    }

    // MARK: The table

    @Test("Every known service has a usable home link and exact, lowercase hosts")
    func table() throws {
        let services = StandardLinkAllowList.services
        #expect(Set(services.map(\.id)).count == services.count)
        #expect(Set(services.map(\.homeLink)).count == services.count)
        var hosts: Set<String> = []
        for service in services {
            let home = try #require(URL(string: service.homeLink))
            #expect(home.scheme != nil && home.scheme != "http")
            #expect(allowList.permits(home))
            #expect(!service.name.isEmpty)
            #expect(!service.tmdbProviderIDs.isEmpty)
            #expect(!service.titlePaths.isEmpty)
            for (host, prefixes) in service.titlePaths {
                #expect(host == host.lowercased())
                #expect(host.contains(".") && !host.contains("/") && !host.contains("*"))
                // No host belongs to two services.
                #expect(hosts.insert(host).inserted)
                for prefix in prefixes {
                    #expect(prefix.hasPrefix("/") && prefix.hasSuffix("/"))
                }
            }
        }
    }

    // MARK: The check before opening

    @Test("A URL the allow-list made is permitted")
    func permitsOwnLinks() throws {
        let link = try #require(
            allowList.watchLink(
                serviceID: "netflix", receivedLink: "https://www.netflix.com/title/70143836?x=1"))
        #expect(allowList.permits(try #require(link.titleURL)))
        #expect(allowList.permits(link.homeURL))
    }

    @Test(
        "A URL the allow-list would not make is not permitted",
        arguments: [
            "https://evil.example/", "https://www.netflix.com/title/1?next=evil",
            "https://www.netflix.com/browse", "http://www.netflix.com/title/1",
            "nflx://evil.example/title/1", "nflx:", "javascript:alert(1)", "file:///etc/passwd",
            "https://www.netflix.com.evil.example/title/1", "tel:5551234", "prefs:root=General",
        ])
    func refusesOtherLinks(text: String) throws {
        #expect(!allowList.permits(try #require(URL(string: text))))
    }
}
