// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Ingest",
    platforms: [.macOS(.v11), .iOS(.v15)],
    products: [.library(name: "Ingest", targets: ["Ingest"])],
    targets: [
        .target(name: "Ingest"),
        .testTarget(name: "IngestTests", dependencies: ["Ingest"])
    ]
)
