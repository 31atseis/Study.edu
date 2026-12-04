// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Review",
    platforms: [.macOS(.v11), .iOS(.v15)],
    products: [.library(name: "Review", targets: ["Review"])],
    targets: [.target(name: "Review"), .testTarget(name: "ReviewTests", dependencies: ["Review"])]
)
