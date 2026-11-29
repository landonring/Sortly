// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacOrganizer",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "MacOrganizer", targets: ["MacOrganizer"])
    ],
    targets: [
        .executableTarget(
            name: "MacOrganizer",
            path: "Sources/MacOrganizer",
            exclude: ["Resources"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
