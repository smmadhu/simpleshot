// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SimpleShot",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SimpleShot", targets: ["SimpleShot"])
    ],
    targets: [
        // Pure rules and data logic with no SwiftUI or AppKit UI, so tests run without the app.
        .target(name: "SimpleShotKit"),
        .executableTarget(
            name: "SimpleShot",
            dependencies: ["SimpleShotKit"],
            path: "Sources/SimpleShot",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(name: "SimpleShotKitTests", dependencies: ["SimpleShotKit"])
    ]
)
