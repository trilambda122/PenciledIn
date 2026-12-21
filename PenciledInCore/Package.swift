// swift-tools-version: 6.2

import PackageDescription

// PenciledInCore holds the models, services, and view models for Penciled In.
// The tvOS app target holds only views and imports this package.
//
// macOS is listed so `swift test --package-path PenciledInCore` runs on the Mac
// without a simulator. iOS is listed for the future iPhone app.
//
// This package must never gain a dependency. Apple frameworks only.
let package = Package(
    name: "PenciledInCore",
    platforms: [
        .tvOS("27.0"),
        .iOS("27.0"),
        .macOS("27.0"),
    ],
    products: [
        .library(name: "PenciledInCore", targets: ["PenciledInCore"])
    ],
    targets: [
        .target(name: "PenciledInCore"),
        .testTarget(
            name: "PenciledInCoreTests",
            dependencies: ["PenciledInCore"],
            // Saved sample responses from the web services. No test calls one.
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
