// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sill",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "SillCore",
            targets: ["SillCore"]
        ),
        .executable(
            name: "SillApp",
            targets: ["SillApp"]
        )
    ],
    targets: [
        .target(
            name: "SillCore",
            path: "Sources/SillCore"
        ),
        .executableTarget(
            name: "SillApp",
            dependencies: ["SillCore"],
            path: "Sources/SillApp"
        ),
        .testTarget(
            name: "SillCoreTests",
            dependencies: ["SillCore"],
            path: "Tests/SillCoreTests"
        )
    ]
)
