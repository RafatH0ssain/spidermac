// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "spidermac",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "SpiderCore", targets: ["SpiderCore"]),
        .executable(name: "spidermac", targets: ["SpiderMacApp"])
    ],
    targets: [
        .target(
            name: "SpiderCore",
            path: "Sources/SpiderCore"
        ),
        .executableTarget(
            name: "SpiderMacApp",
            dependencies: ["SpiderCore"],
            path: "Sources/SpiderMacApp"
        ),
        .testTarget(
            name: "SpiderCoreTests",
            dependencies: ["SpiderCore", "SpiderMacApp"],
            path: "Tests/SpiderCoreTests"
        )
    ]
)
