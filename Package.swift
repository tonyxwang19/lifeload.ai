// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "LifeLoad",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "LifeLoad", targets: ["LifeLoadApp"]),
        .library(name: "LifeLoadCore", targets: ["LifeLoadCore"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/modelcontextprotocol/swift-sdk.git",
            exact: "0.12.1"
        )
    ],
    targets: [
        .target(
            name: "LifeLoadCore",
            path: "Sources/LifeLoadCore",
            linkerSettings: [
                .linkedFramework("EventKit")
            ]
        ),
        .executableTarget(
            name: "LifeLoadApp",
            dependencies: [
                "LifeLoadCore",
                .product(name: "MCP", package: "swift-sdk")
            ],
            path: "Sources/LifeLoadApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("Network"),
                .linkedFramework("Security")
            ]
        ),
        .testTarget(
            name: "LifeLoadCoreTests",
            dependencies: ["LifeLoadCore"],
            path: "Tests/LifeLoadCoreTests"
        ),
        .testTarget(
            name: "LifeLoadAppTests",
            dependencies: ["LifeLoadApp", "LifeLoadCore"],
            path: "Tests/LifeLoadAppTests"
        )
    ]
)
