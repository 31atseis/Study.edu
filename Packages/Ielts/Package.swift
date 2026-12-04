// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Ielts",
    platforms: [.macOS(.v11), .iOS(.v15)],
    products: [.library(name: "Ielts", targets: ["Ielts"])],
    targets: [.target(name: "Ielts"), .testTarget(name: "IeltsTests", dependencies: ["Ielts"])]
)
