// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "DesignSystem",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "DesignSystem",
            targets: ["DesignSystem"]
        )
    ],
    dependencies: [
        .package(path: "../FolioCore")
    ],
    targets: [
        .target(
            name: "DesignSystem",
            dependencies: ["FolioCore"],
            path: "Sources/DesignSystem"
        )
    ]
)
