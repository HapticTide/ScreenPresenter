// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "ScreenPresenterUI",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "ScreenPresenterUI", targets: ["ScreenPresenterUI"]),
    ],
    dependencies: [
        .package(path: "../ScreenPresenterCore"),
    ],
    targets: [
        .target(
            name: "ScreenPresenterUI",
            dependencies: [
                .product(name: "ScreenPresenterCore", package: "ScreenPresenterCore"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
        .testTarget(
            name: "ScreenPresenterUITests",
            dependencies: [
                "ScreenPresenterUI",
                .product(name: "ScreenPresenterCore", package: "ScreenPresenterCore"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
