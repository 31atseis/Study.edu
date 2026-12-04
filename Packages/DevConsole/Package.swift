// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DevConsole",
    platforms: [.macOS(.v11), .iOS(.v15)],
    products: [.library(name: "DevConsole", targets: ["DevConsole"])],
    dependencies: [.package(path: "../Core")],
    targets: [
        .target(name: "DevConsole", dependencies: [.product(name: "StudyCore", package: "Core")]),
        .testTarget(name: "DevConsoleTests", dependencies: ["DevConsole", .product(name: "StudyCore", package: "Core")])
    ]
)
