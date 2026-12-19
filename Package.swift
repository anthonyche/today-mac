// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Today",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "Today", targets: ["Today"])],
    targets: [
        .target(name: "TodayCore"),
        .executableTarget(name: "Today", dependencies: ["TodayCore"]),
        .testTarget(name: "TodayCoreTests", dependencies: ["TodayCore"])
    ]
)
