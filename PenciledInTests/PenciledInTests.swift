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

    /// App Transport Security must stay fully on: no exceptions of any kind.
    @Test func appTransportSecurityHasNoExceptions() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity") == nil)
    }

}
