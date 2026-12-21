import Foundation

/// Review scores from OMDb.
///
/// OMDb takes its API key in the query string, so the request URL is itself a
/// secret. This type logs nothing, never puts the URL or an underlying error
/// in what it throws, and redacts its description and mirror.
public struct OMDbScoreProvider: ScoreProvider {
    private static let host = "www.omdbapi.com"
    /// OMDb responses are a few kilobytes. Anything much larger is not one.
    private static let bodyBytes = 200_000

    private let apiKey: String
    private let transport: any HTTPTransport

    public init(apiKey: String, transport: any HTTPTransport = URLSessionHTTPTransport()) {
        self.apiKey = apiKey
        self.transport = transport
    }

    public func scores(imdbID: String) async throws -> Scores {
        // Only a well-formed identifier is ever sent.
        guard let imdbID = ResponseSanitizer.imdbID(imdbID) else { return .none }

        var components = URLComponents()
        components.scheme = "https"
        components.host = Self.host
        components.path = "/"
        components.queryItems = [
            URLQueryItem(name: "apikey", value: apiKey),
            URLQueryItem(name: "i", value: imdbID),
        ]
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw ScoreProviderError.unavailable }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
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
            // The underlying error is dropped on purpose: a URLError carries
            // the failing URL, and this URL contains the key.
            throw ScoreProviderError.unavailable
        }

        switch response.statusCode {
        case 200: break
        case 401, 403: throw ScoreProviderError.unauthorized
        default: throw ScoreProviderError.unavailable
        }

        guard data.count <= Self.bodyBytes, String(validating: data, as: UTF8.self) != nil,
            let body = try? JSONDecoder().decode(OMDbResponse.self, from: data)
        else {
            throw ScoreProviderError.malformedResponse
        }
        return try body.scores()
    }
}

extension OMDbScoreProvider: CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable
{
    public var description: String { "OMDbScoreProvider(redacted)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: [:]) }
}

/// The part of an OMDb title response that is read. Everything else in the
/// response is ignored.
struct OMDbResponse: Decodable {
    struct Rating: Decodable {
        let source: String
        let value: String

        enum CodingKeys: String, CodingKey {
            case source = "Source"
            case value = "Value"
        }
    }

    /// "True" or "False", as a string.
    let response: String
    let ratings: LossyList<Rating>?
    let imdbRating: String?
    let metascore: String?

    enum CodingKeys: String, CodingKey {
        case response = "Response"
        case ratings = "Ratings"
        case imdbRating
        case metascore = "Metascore"
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        response = try container.decode(String.self, forKey: .response)
        // A field of the wrong type costs that field, not the response.
        ratings = try? container.decodeIfPresent(LossyList<Rating>.self, forKey: .ratings)
        imdbRating = try? container.decodeIfPresent(String.self, forKey: .imdbRating)
        metascore = try? container.decodeIfPresent(String.self, forKey: .metascore)
    }

    /// The scores in the response. OMDb answers a title it does not know with
    /// HTTP 200 and `Response` set to "False"; that is "no scores".
    func scores() throws -> Scores {
        switch response {
        case "True": break
        case "False": return .none
        default: throw ScoreProviderError.malformedResponse
        }

        var imdb: Double?
        var rottenTomatoes: Int?
        var metacritic: Int?
        // The first usable value from each source wins.
        for rating in ratings?.elements ?? [] {
            switch rating.source {
            case "Internet Movie Database": imdb = imdb ?? Self.outOfTen(rating.value)
            case "Rotten Tomatoes":
                rottenTomatoes = rottenTomatoes ?? Self.percentage(rating.value)
            case "Metacritic": metacritic = metacritic ?? Self.outOfHundred(rating.value)
            default: break
            }
        }
        // The same two scores also arrive as fields of their own.
        imdb = imdb ?? Self.decimal(imdbRating)
        metacritic = metacritic ?? Self.wholeNumber(metascore)

        return Scores(imdb: imdb, rottenTomatoes: rottenTomatoes, metacritic: metacritic)
    }

    // MARK: Parsing
    //
    // Each format is matched whole. Anything else, such as "N/A", is no score.
    // `Scores` then drops a number outside its range.

    /// "8.7/10"
    static func outOfTen(_ value: String) -> Double? {
        guard let match = value.wholeMatch(of: /([0-9]{1,2}(\.[0-9])?)\/10/) else { return nil }
        return Double(match.1)
    }

    /// "83%"
    static func percentage(_ value: String) -> Int? {
        guard let match = value.wholeMatch(of: /([0-9]{1,3})%/) else { return nil }
        return Int(match.1)
    }

    /// "73/100"
    static func outOfHundred(_ value: String) -> Int? {
        guard let match = value.wholeMatch(of: /([0-9]{1,3})\/100/) else { return nil }
        return Int(match.1)
    }

    /// "8.7"
    static func decimal(_ value: String?) -> Double? {
        guard let value, value.wholeMatch(of: /[0-9]{1,2}(\.[0-9])?/) != nil else { return nil }
        return Double(value)
    }

    /// "73"
    static func wholeNumber(_ value: String?) -> Int? {
        guard let value, value.wholeMatch(of: /[0-9]{1,3}/) != nil else { return nil }
        return Int(value)
    }
}
