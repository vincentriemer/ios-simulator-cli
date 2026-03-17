// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "ios-simulator",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(name: "IOSSimulatorCore", targets: ["IOSSimulatorCore"]),
        .executable(name: "ios-simulator", targets: ["ios-simulator"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0"),
    ],
    targets: [
        .target(
            name: "IOSSimulatorCore",
            dependencies: [
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .executableTarget(
            name: "ios-simulator",
            dependencies: ["IOSSimulatorCore"]
        ),
        .testTarget(
            name: "IOSSimulatorCoreTests",
            dependencies: ["IOSSimulatorCore"]
        ),
        .testTarget(
            name: "IOSSimulatorSmokeTests",
            dependencies: ["IOSSimulatorCore"]
        ),
    ]
)
