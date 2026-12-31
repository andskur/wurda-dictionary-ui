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
        .package(url: "https://github.com/andskur/wurda-swift.git", exact: "0.15.0"),
        .package(url: "https://github.com/andskur/wurda-design.git", exact: "0.3.0"),
    ],
    targets: [
        .target(
            name: "WurdaDictionaryCore",
            dependencies: [
                .product(name: "Wurda", package: "wurda-swift"),
                .product(name: "WurdaDesign", package: "wurda-design"),
                .product(name: "WurdaDesignUI", package: "wurda-design"),
                .product(name: "WurdaMapUI", package: "wurda-design", condition: .when(platforms: [.iOS, .macOS])),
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
                .product(name: "WurdaMapUI", package: "wurda-design", condition: .when(platforms: [.iOS])),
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
                .product(name: "WurdaMapUI", package: "wurda-design", condition: .when(platforms: [.macOS])),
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
                .product(name: "WurdaMapUI", package: "wurda-design", condition: .when(platforms: [.iOS, .macOS])),
            ],
            path: "Tests/WurdaDictionaryCoreTests"
        ),
        .testTarget(
            name: "WurdaDictionaryMacTests",
            dependencies: [
                "WurdaDictionaryCore",
                "WurdaDictionaryMac",
                .product(name: "WurdaDesign", package: "wurda-design"),
                .product(name: "WurdaMapUI", package: "wurda-design", condition: .when(platforms: [.macOS])),
            ],
            path: "Tests/WurdaDictionaryMacTests"
        ),
    ]
)
