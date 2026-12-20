// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "masks",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "Masks", targets: ["Masks"]),
        .library(name: "MasksUI", targets: ["MasksUI"]),
    ],
    targets: [
        .target(name: "Masks", path: "swift/Sources/Masks"),
        .target(name: "MasksUI", dependencies: ["Masks"], path: "swift/Sources/MasksUI"),
        .testTarget(name: "MasksTests", dependencies: ["Masks"], path: "swift/Tests/MasksTests"),
        .testTarget(name: "MasksUITests", dependencies: ["MasksUI"], path: "swift/Tests/MasksUITests"),
    ]
)
