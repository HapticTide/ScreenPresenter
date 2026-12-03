// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "ScreenPresenterCore",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "ScreenPresenterCore", targets: ["ScreenPresenterCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.9.1"),
    ],
    targets: [
        .target(
            name: "ScreenPresenterCore",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
                .enableUpcomingFeature("BareSlashRegexLiterals"),
            ]
        ),
        .testTarget(
            name: "ScreenPresenterCoreTests",
            dependencies: ["ScreenPresenterCore"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
                .enableUpcomingFeature("BareSlashRegexLiterals"),
            ]
        ),
    ]
)
