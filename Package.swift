// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WurdaDictionaryUI",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
        .watchOS("27.0"),
    ],
    products: [
        .library(name: "WurdaDictionaryCore", targets: ["WurdaDictionaryCore"]),
        .library(name: "WurdaDictionaryIOS", targets: ["WurdaDictionaryIOS"]),
        .library(name: "WurdaDictionaryMac", targets: ["WurdaDictionaryMac"]),
        .library(name: "WurdaDictionaryWatch", targets: ["WurdaDictionaryWatch"]),
        .executable(name: "WordIndexGenerator", targets: ["WordIndexGenerator"]),
    ],
    dependencies: [
        .package(url: "https://github.com/andskur/wurda-swift.git", revision: "65b718acf4f07a0672b2103b0edc17d09c06aef8"),
        .package(url: "https://github.com/andskur/wurda-design.git", exact: "0.1.0"),
    ],
    targets: [
        .target(
            name: "WurdaDictionaryCore",
            dependencies: [
                .product(name: "Wurda", package: "wurda-swift"),
                .product(name: "WurdaDesign", package: "wurda-design"),
                .product(name: "WurdaDesignUI", package: "wurda-design"),
            ],
            path: "Sources/WurdaDictionaryCore"
        ),
        .target(
            name: "WurdaDictionaryIOS",
            dependencies: [
                "WurdaDictionaryCore",
                .product(name: "Wurda", package: "wurda-swift"),
                .product(name: "WurdaDesign", package: "wurda-design"),
                .product(name: "WurdaDesignUI", package: "wurda-design"),
            ],
            path: "Sources/WurdaDictionaryIOS",
            resources: [
                .process("Resources"),
            ]
        ),
        .target(
            name: "WurdaDictionaryMac",
            dependencies: [
                "WurdaDictionaryCore",
                .product(name: "Wurda", package: "wurda-swift"),
                .product(name: "WurdaDesign", package: "wurda-design"),
                .product(name: "WurdaDesignUI", package: "wurda-design"),
            ],
            path: "Sources/WurdaDictionaryMac",
            resources: [
                .process("Resources"),
            ]
        ),
        .target(
            name: "WurdaDictionaryWatch",
            dependencies: [
                "WurdaDictionaryCore",
                .product(name: "Wurda", package: "wurda-swift"),
                .product(name: "WurdaDesign", package: "wurda-design"),
                .product(name: "WurdaDesignUI", package: "wurda-design"),
            ],
            path: "Sources/WurdaDictionaryWatch"
        ),
        .executableTarget(
            name: "WordIndexGenerator",
            dependencies: [
                .product(name: "Wurda", package: "wurda-swift"),
            ],
            path: "Sources/WordIndexGenerator"
        ),
        .testTarget(
            name: "WurdaDictionaryCoreTests",
            dependencies: [
                "WurdaDictionaryCore",
                .product(name: "Wurda", package: "wurda-swift"),
                .product(name: "WurdaDesign", package: "wurda-design"),
                .product(name: "WurdaDesignUI", package: "wurda-design"),
            ],
            path: "Tests/WurdaDictionaryCoreTests"
        ),
        .testTarget(
            name: "WurdaDictionaryMacTests",
            dependencies: [
                "WurdaDictionaryCore",
                "WurdaDictionaryMac",
                .product(name: "WurdaDesign", package: "wurda-design"),
            ],
            path: "Tests/WurdaDictionaryMacTests"
        ),
    ]
)
