import Foundation

/// Size limits applied to everything read from a web service. Responses are
/// untrusted, so nothing unbounded is passed on to the interface.
enum ResponseLimits {
    /// The largest response body that is decoded at all.
    static let bodyBytes = 2_000_000
    /// The most titles kept from one list response.
    static let listItems = 40
    static let castMembers = 20
    static let genres = 8
    /// The most providers kept in one availability group.
    static let providersPerGroup = 20
    static let titleLength = 300
    static let nameLength = 200
    static let overviewLength = 2_000
    static let searchQueryLength = 100
}

/// Cleans individual values read from a web service. Each function returns
/// `nil` for a value that is not usable.
enum ResponseSanitizer {
    /// Trims text, turns line breaks and tabs into spaces, drops other control
    /// characters, and cuts the result to a maximum length.
    static func text(_ value: String?, maxLength: Int) -> String? {
        guard let value else { return nil }
        var scalars = String.UnicodeScalarView()
        for scalar in value.unicodeScalars {
            if CharacterSet.newlines.contains(scalar) || scalar == "\t" {
                scalars.append(" ")
            } else if !CharacterSet.controlCharacters.contains(scalar) {
                scalars.append(scalar)
            }
        }
        let cleaned = String(scalars).trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty else { return nil }
        return String(cleaned.prefix(maxLength))
    }

    /// Accepts a TMDB image path: one path segment that names a JPEG or PNG
    /// file. Anything else, such as a full URL or a path with `..`, is refused.
    /// SVG files are refused because the interface cannot draw them.
    static func imagePath(_ value: String?) -> String? {
        guard let value, value.wholeMatch(of: /\/[A-Za-z0-9_-]{1,100}\.(jpg|jpeg|png)/) != nil
        else { return nil }
        return value
    }

    /// Accepts an IMDb title identifier such as `tt0133093`.
    static func imdbID(_ value: String?) -> String? {
        guard let value, value.wholeMatch(of: /tt[0-9]{5,12}/) != nil else { return nil }
        return value
    }

    /// Accepts a YouTube video identifier.
    static func youTubeKey(_ value: String?) -> String? {
        guard let value, value.wholeMatch(of: /[A-Za-z0-9_-]{6,20}/) != nil else { return nil }
        return value
    }

    /// Reads the year from a date written as `1999-03-31`.
    static func year(_ value: String?) -> Int? {
        guard let value, let match = value.wholeMatch(of: /([0-9]{4})-[0-9]{2}-[0-9]{2}/) else {
            return nil
        }
        return Int(match.1)
    }
}

/// Decodes a JSON array and keeps the elements that decode, dropping any that
/// do not. One bad entry in a list then costs that entry, not the whole list.
/// The array itself must still be an array.
struct LossyList<Element: Decodable>: Decodable {
    /// Decoding stops after this many elements, however long the array is.
    private static var hardLimit: Int { 500 }

    let elements: [Element]

    init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var elements: [Element] = []
        while !container.isAtEnd, elements.count < Self.hardLimit {
            if let element = try? container.decode(Element.self) {
                elements.append(element)
            } else {
                // A failed decode does not advance the container. Step over
                // the bad element; if even that fails, stop.
                guard (try? container.decode(Skipped.self)) != nil else { break }
            }
        }
        self.elements = elements
    }

    /// Decodes from any JSON value and reads nothing.
    private struct Skipped: Decodable {
        init(from decoder: any Decoder) throws {}
    }
}
