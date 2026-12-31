// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "FolioCore",
    defaultLocalization: "zh-Hans",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "FolioCore",
            targets: ["FolioCore"]
        )
    ],
    targets: [
        .target(
            name: "FolioCore",
            path: "Sources/FolioCore",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "FolioCoreTests",
            dependencies: ["FolioCore"],
            path: "Tests/FolioCoreTests"
        )
    ]
)
