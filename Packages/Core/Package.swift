// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "StudyCore",
    platforms: [.macOS(.v11), .iOS(.v15)],
    products: [.library(name: "StudyCore", targets: ["StudyCore"])],
    targets: [
        .target(name: "StudyCore", resources: [.process("Resources")]),
        .testTarget(name: "StudyCoreTests", dependencies: ["StudyCore"])
    ]
)
