// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DesignSystem",
    platforms: [.macOS(.v11), .iOS(.v15)],
    products: [.library(name: "DesignSystem", targets: ["DesignSystem"])],
    targets: [
        .target(name: "DesignSystem", resources: [.copy("Resources/Math")]),
        .testTarget(name: "DesignSystemTests", dependencies: ["DesignSystem"])
    ]
)
