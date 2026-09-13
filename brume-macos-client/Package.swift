// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BrumeClient",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "GLiNetKit", targets: ["GLiNetKit"]),
        .executable(name: "BrumeClient", targets: ["BrumeClient"]),
    ],
    targets: [
        .target(name: "GLiNetKit"),
        .executableTarget(
            name: "BrumeClient",
            dependencies: ["GLiNetKit"]
        ),
        .testTarget(
            name: "GLiNetKitTests",
            dependencies: ["GLiNetKit"]
        ),
    ]
)
