// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CyberCourse",
    platforms: [.macOS(.v11), .iOS(.v15)],
    products: [.library(name: "CyberCourse", targets: ["CyberCourse"])],
    dependencies: [.package(path: "../ProblemEngine")],
    targets: [
        .target(name: "CyberCourse", dependencies: ["ProblemEngine"]),
        .testTarget(name: "CyberCourseTests", dependencies: ["CyberCourse", "ProblemEngine"])
    ]
)
