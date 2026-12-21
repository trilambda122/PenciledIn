//
//  PenciledInTests.swift
//  PenciledInTests
//
//  Created by Shane Schilling on 12/21/26.
//

import Foundation
import PenciledInCore
import Testing

/// Checks that belong to the app bundle itself. Logic tests live in the
/// PenciledInCore package.
struct PenciledInTests {

    /// The build must carry the three API keys from Config/Secrets.xcconfig
    /// into the app's Info.plist. If this fails, fill in that file.
    /// On failure the error names the missing Info.plist keys, never a value.
    @Test func apiKeysReachTheAppBundle() {
        #expect(throws: Never.self) {
            _ = try APICredentials(bundle: .main)
        }
    }

    /// The privacy manifest ships in the app and says what `docs/SECURITY.md`
    /// promises: no tracking, no collected data, and one required-reason API,
    /// `UserDefaults`, read and written only by the app itself (recent
    /// searches).
    @Test func privacyManifestIsBundledAndAccurate() throws {
        let url = try #require(
            Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try #require(
            try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
                as? [String: Any])

        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        #expect((manifest["NSPrivacyTrackingDomains"] as? [String])?.isEmpty == true)
        #expect((manifest["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)

        let accessed = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        #expect(accessed.count == 1)
        #expect(
            accessed.first?["NSPrivacyAccessedAPIType"] as? String
                == "NSPrivacyAccessedAPICategoryUserDefaults")
        #expect(accessed.first?["NSPrivacyAccessedAPITypeReasons"] as? [String] == ["CA92.1"])
    }

    /// App Transport Security must stay fully on: no exceptions of any kind.
    @Test func appTransportSecurityHasNoExceptions() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity") == nil)
    }

}
