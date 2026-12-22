// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "PaceBar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "PaceBar", targets: ["PaceBar"])
    ],
    targets: [
        .executableTarget(
            name: "PaceBar",
            path: "Sources/PaceBar"
        )
    ]
)
