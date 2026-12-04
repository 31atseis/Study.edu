// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ProblemEngine",
    platforms: [.macOS(.v11), .iOS(.v15)],
    products: [.library(name: "ProblemEngine", targets: ["ProblemEngine"])],
    dependencies: [.package(path: "../MathKit")],
    targets: [
        .target(name: "ProblemEngine", dependencies: [.product(name: "MathKit", package: "MathKit")]),
        .testTarget(name: "ProblemEngineTests", dependencies: ["ProblemEngine", .product(name: "MathKit", package: "MathKit")])
    ]
)
