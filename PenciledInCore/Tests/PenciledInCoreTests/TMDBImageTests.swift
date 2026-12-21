import Foundation
import Testing

@testable import PenciledInCore

@Suite("TMDB images")
struct TMDBImageTests {
    @Test(
        "An image URL is on the TMDB image host over HTTPS at the right size",
        arguments: [
            (TMDBImage.Size.poster, "https://image.tmdb.org/t/p/w500/abcDEF123_-.jpg"),
            (.backdrop, "https://image.tmdb.org/t/p/w1280/abcDEF123_-.jpg"),
            (.logo, "https://image.tmdb.org/t/p/w500/abcDEF123_-.jpg"),
            (.profile, "https://image.tmdb.org/t/p/w185/abcDEF123_-.jpg"),
            (.providerLogo, "https://image.tmdb.org/t/p/w92/abcDEF123_-.jpg"),
        ])
    func urlForSize(size: TMDBImage.Size, expected: String) {
        #expect(TMDBImage.url(path: "/abcDEF123_-.jpg", size: size)?.absoluteString == expected)
    }

    @Test("JPEG and PNG paths are accepted", arguments: ["/a.jpg", "/a.jpeg", "/a.png"])
    func acceptedExtensions(path: String) throws {
        let url = try #require(TMDBImage.url(path: path, size: .poster))

        #expect(url.scheme == "https")
        #expect(url.host == "image.tmdb.org")
        #expect(url.path == "/t/p/w500\(path)")
        #expect(url.query == nil)
    }

    @Test("A missing path gives no URL")
    func missingPath() {
        #expect(TMDBImage.url(path: nil, size: .poster) == nil)
    }

    @Test("An overlong path gives no URL")
    func overlongPath() {
        let path = "/" + String(repeating: "a", count: 101) + ".jpg"

        #expect(TMDBImage.url(path: path, size: .poster) == nil)
    }
}
