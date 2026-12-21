import Foundation

/// Why the API keys could not be read.
public enum APICredentialsError: Error, Equatable, Sendable {
    /// One or more keys are absent or empty. The associated value lists the
    /// Info.plist key names, never a key's value.
    case missing(infoKeys: [String])
}

/// The three web service keys, read from the app's Info.plist.
///
/// The values come from `Config/Secrets.xcconfig` at build time. This type
/// never prints them: its descriptions and its mirror are redacted, so a key
/// cannot reach a log through string interpolation, `print`, or `dump`.
public struct APICredentials: Equatable, Sendable {
    /// The Info.plist key names. They must match `PenciledIn/Info.plist`.
    public enum InfoKey {
        public static let tmdbReadToken = "TMDBReadToken"
        public static let omdbAPIKey = "OMDbAPIKey"
        public static let streamingAvailabilityKey = "StreamingAvailabilityKey"
    }

    public let tmdbReadToken: String
    public let omdbAPIKey: String
    public let streamingAvailabilityKey: String

    /// Reads the keys from an Info.plist dictionary.
    ///
    /// - Throws: `APICredentialsError.missing` naming every key that is
    ///   absent, empty, or still an unexpanded build setting reference.
    public init(infoDictionary: [String: Any]) throws {
        var missing: [String] = []

        func value(for infoKey: String) -> String {
            let raw = (infoDictionary[infoKey] as? String) ?? ""
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix("$(") {
                missing.append(infoKey)
            }
            return trimmed
        }

        let tmdbReadToken = value(for: InfoKey.tmdbReadToken)
        let omdbAPIKey = value(for: InfoKey.omdbAPIKey)
        let streamingAvailabilityKey = value(for: InfoKey.streamingAvailabilityKey)

        guard missing.isEmpty else {
            throw APICredentialsError.missing(infoKeys: missing)
        }
        self.tmdbReadToken = tmdbReadToken
        self.omdbAPIKey = omdbAPIKey
        self.streamingAvailabilityKey = streamingAvailabilityKey
    }

    /// Reads the keys from a bundle's Info.plist. Pass `Bundle.main` in the app.
    public init(bundle: Bundle) throws {
        try self.init(infoDictionary: bundle.infoDictionary ?? [:])
    }
}

extension APICredentials: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { "APICredentials(redacted)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: [:]) }
}
