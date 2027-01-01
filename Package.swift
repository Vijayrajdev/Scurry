// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Scurry",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ScurryCore"),
        .executableTarget(name: "Scurry", dependencies: ["ScurryCore"]),
        .testTarget(name: "ScurryCoreTests", dependencies: ["ScurryCore"]),
    ]
)
