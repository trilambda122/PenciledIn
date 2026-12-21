import Foundation

/// The review scores for one title. Any of them may be missing: OMDb usually
/// has only the IMDb rating for a TV show, and nothing for a title that has
/// not been released.
public struct Scores: Hashable, Sendable, Codable {
    /// The IMDb rating, from 0 to 10.
    public let imdb: Double?
    /// The Rotten Tomatoes critic score, a percentage from 0 to 100.
    public let rottenTomatoes: Int?
    /// The Metacritic score, from 0 to 100.
    public let metacritic: Int?

    /// No scores at all.
    public static let none = Scores()

    /// A value outside its range is dropped, wherever it came from.
    public init(imdb: Double? = nil, rottenTomatoes: Int? = nil, metacritic: Int? = nil) {
        self.imdb = imdb.flatMap { (0...10).contains($0) ? $0 : nil }
        self.rottenTomatoes = rottenTomatoes.flatMap { (0...100).contains($0) ? $0 : nil }
        self.metacritic = metacritic.flatMap { (0...100).contains($0) ? $0 : nil }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Through the checking initializer, so a damaged cache file cannot
        // put an impossible score on screen.
        self.init(
            imdb: try container.decodeIfPresent(Double.self, forKey: .imdb),
            rottenTomatoes: try container.decodeIfPresent(Int.self, forKey: .rottenTomatoes),
            metacritic: try container.decodeIfPresent(Int.self, forKey: .metacritic))
    }

    public var isEmpty: Bool {
        imdb == nil && rottenTomatoes == nil && metacritic == nil
    }

    // MARK: Text

    /// The IMDb rating as shown, such as "8.7".
    public var imdbText: String? {
        imdb.map { String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), $0) }
    }

    /// The Rotten Tomatoes score as shown, such as "83%".
    public var rottenTomatoesText: String? {
        rottenTomatoes.map { "\($0)%" }
    }

    /// The Metacritic score as shown, such as "73".
    public var metacriticText: String? {
        metacritic.map(String.init)
    }

    /// The line under a focused poster, such as "IMDb 8.7 · RT 83%". It shows
    /// the two scores people browse by; Metacritic appears on the Detail
    /// screen. `nil` when neither is known.
    public var browsingLine: String? {
        var parts: [String] = []
        if let imdbText {
            parts.append("IMDb \(imdbText)")
        }
        if let rottenTomatoesText {
            parts.append("RT \(rottenTomatoesText)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The same line as VoiceOver should read it, such as "IMDb 8.7, Rotten
    /// Tomatoes 83 percent".
    public var spokenBrowsingLine: String? {
        var parts: [String] = []
        if let imdbText {
            parts.append("IMDb \(imdbText)")
        }
        if let rottenTomatoes {
            parts.append("Rotten Tomatoes \(rottenTomatoes) percent")
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}
