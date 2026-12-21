import Foundation

/// Streaming links from the Streaming Availability API (Movie of the Night),
/// using a key issued directly by the provider.
///
/// The key travels only in the `X-API-Key` header, never in a URL. This type
/// logs nothing and redacts its description and mirror. Every link in a
/// response goes through the allow-list; none is passed on as received.
public struct StreamingAvailabilityLinkProvider: StreamingLinkProvider {
    private static let host = "api.movieofthenight.com"
    /// The country whose availability is requested and read.
    private static let country = "us"
    /// The most options read from one response.
    static let maximumOptions = 100

    private let apiKey: String
    private let transport: any HTTPTransport
    private let allowList: any LinkAllowList

    public init(
        apiKey: String,
        allowList: any LinkAllowList = StandardLinkAllowList(),
        transport: any HTTPTransport = URLSessionHTTPTransport()
    ) {
        self.apiKey = apiKey
        self.allowList = allowList
        self.transport = transport
    }

    public func options(tmdbID: Int, mediaType: MediaType) async throws -> [StreamingOption] {
        guard tmdbID > 0 else { return [] }
        let showID = "\(mediaType.rawValue)/\(tmdbID)"

        var components = URLComponents()
        components.scheme = "https"
        components.host = Self.host
        components.path = "/v4/shows/\(showID)"
        components.queryItems = [
            URLQueryItem(name: "country", value: Self.country),
            // Leave out seasons and episodes; a show is tracked as a whole.
            URLQueryItem(name: "series_granularity", value: "show"),
        ]
        guard let url = components.url else { throw StreamingLinkError.unavailable }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            // The underlying error is dropped on purpose; nothing raw from
            // the network reaches the viewer.
            throw StreamingLinkError.unavailable
        }

        switch response.statusCode {
        case 200: break
        case 401, 403: throw StreamingLinkError.unauthorized
        // The service does not know the title: there is nothing to watch.
        case 404: return []
        default: throw StreamingLinkError.unavailable
        }

        guard data.count <= ResponseLimits.bodyBytes,
            String(validating: data, as: UTF8.self) != nil,
            let show = try? JSONDecoder().decode(StreamingAvailabilityShow.self, from: data),
            // An answer about another title is not an answer.
            show.tmdbID == showID
        else {
            throw StreamingLinkError.malformedResponse
        }
        return show.options(country: Self.country, allowList: allowList)
    }
}

extension StreamingAvailabilityLinkProvider: CustomStringConvertible,
    CustomDebugStringConvertible, CustomReflectable
{
    public var description: String { "StreamingAvailabilityLinkProvider(redacted)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: [:]) }
}

/// The part of a `/shows/{id}` response that is read.
struct StreamingAvailabilityShow: Decodable {
    struct Option: Decodable {
        struct Service: Decodable {
            let id: String
        }

        let service: Service
        let type: String
        /// The title's page on the service. A field of the wrong type is
        /// treated as no link.
        let link: String?

        enum CodingKeys: String, CodingKey {
            case service, type, link
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            service = try container.decode(Service.self, forKey: .service)
            type = try container.decode(String.self, forKey: .type)
            link = try? container.decodeIfPresent(String.self, forKey: .link)
        }
    }

    /// The title as `movie/603` or `tv/1396`.
    let tmdbID: String
    let streamingOptions: [String: LossyList<Option>]

    enum CodingKeys: String, CodingKey {
        case tmdbID = "tmdbId"
        case streamingOptions
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tmdbID = try container.decode(String.self, forKey: .tmdbID)
        // A title with nowhere to watch may leave the field out.
        streamingOptions =
            (try? container.decodeIfPresent(
                [String: LossyList<Option>].self, forKey: .streamingOptions)) ?? [:]
    }

    /// The options on known services, one per service and kind of access,
    /// with included options first. Options on unknown services, and of an
    /// unknown kind, are dropped.
    func options(country: String, allowList: any LinkAllowList) -> [StreamingOption] {
        var seen: Set<String> = []
        var result: [StreamingOption] = []
        let received = (streamingOptions[country]?.elements ?? [])
            .prefix(StreamingAvailabilityLinkProvider.maximumOptions)
        for option in received {
            guard let access = StreamingAccess(rawValue: option.type),
                let link = allowList.watchLink(
                    serviceID: option.service.id, receivedLink: option.link),
                seen.insert("\(link.service.id)/\(access.rawValue)").inserted
            else { continue }
            result.append(StreamingOption(access: access, link: link))
        }
        let order = StreamingAccess.allCases
        // A stable sort: within a kind of access, the service's order stands.
        return result.enumerated().sorted {
            let left = order.firstIndex(of: $0.element.access) ?? 0
            let right = order.firstIndex(of: $1.element.access) ?? 0
            return (left, $0.offset) < (right, $1.offset)
        }.map(\.element)
    }
}
