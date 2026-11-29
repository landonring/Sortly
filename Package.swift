// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sortwell",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Sortwell", targets: ["Sortwell"])
    ],
    targets: [
        .executableTarget(
            name: "Sortwell",
            path: "Sources/Sortwell",
            exclude: ["Resources"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
