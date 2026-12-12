// swift-tools-version: 5.9
import PackageDescription

// The Xcode project builds both platforms. This entry point also builds the Mac
// executable and runs its integration tests with Apple Command Line Tools.
let package = Package(
    name: "Study",
    platforms: [.macOS(.v11), .iOS(.v15)],
    products: [.executable(name: "Study", targets: ["Study"])],
    dependencies: [
        .package(path: "Packages/Core"),
        .package(path: "Packages/DesignSystem"),
        .package(path: "Packages/DevConsole"),
        .package(path: "Packages/Ingest"),
        .package(path: "Packages/ProblemEngine"),
        .package(path: "Packages/Review"),
        .package(path: "Packages/CyberCourse"),
        .package(path: "Packages/Ielts")
    ],
    targets: [
        .executableTarget(
            name: "Study",
            dependencies: [
                .product(name: "StudyCore", package: "Core"),
                .product(name: "DesignSystem", package: "DesignSystem"),
                .product(name: "DevConsole", package: "DevConsole"),
                .product(name: "Ingest", package: "Ingest"),
                .product(name: "ProblemEngine", package: "ProblemEngine"),
                .product(name: "Review", package: "Review"),
                .product(name: "CyberCourse", package: "CyberCourse"),
                .product(name: "Ielts", package: "Ielts")
            ],
            path: "App/Sources"
        ),
        .testTarget(
            name: "StudyIntegrationTests",
            dependencies: [
                .product(name: "StudyCore", package: "Core"),
                .product(name: "DevConsole", package: "DevConsole"),
                .product(name: "Ingest", package: "Ingest")
            ],
            path: "App/Tests"
        )
    ]
)
