// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GobEngine",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "GobEngine", targets: ["GobEngine"]),
    ],
    targets: [
        .target(name: "GobEngine"),
        .testTarget(name: "GobEngineTests", dependencies: ["GobEngine"]),
    ]
)
