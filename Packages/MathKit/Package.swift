// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MathKit",
    platforms: [.macOS(.v11), .iOS(.v15)],
    products: [.library(name: "MathKit", targets: ["MathKit"])],
    targets: [
        .target(name: "MathKit"),
        .testTarget(name: "MathKitTests", dependencies: ["MathKit"])
    ]
)
