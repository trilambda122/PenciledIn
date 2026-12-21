import Foundation

/// Builds image URLs. Images are loaded only from the TMDB image host, over
/// HTTPS. The host is fixed here and is never taken from a response.
public enum TMDBImage {
    public static let host = "image.tmdb.org"

    public enum Size: Sendable {
        case poster
        case backdrop
        case logo
        case profile
        case providerLogo

        var pathComponent: String {
            switch self {
            case .poster: "w500"
            case .backdrop: "w1280"
            case .logo: "w500"
            case .profile: "w185"
            case .providerLogo: "w92"
            }
        }
    }

    /// The URL for an image path from a TMDB response, or `nil` if the path is
    /// missing or is not a plain TMDB image path.
    public static func url(path: String?, size: Size) -> URL? {
        guard let path = ResponseSanitizer.imagePath(path) else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/t/p/\(size.pathComponent)\(path)"
        return components.url
    }
}
