// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sortly",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Sortly", targets: ["Sortly"])
    ],
    targets: [
        .executableTarget(
            name: "Sortly",
            path: "Sources/Sortly",
            exclude: ["Resources"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
