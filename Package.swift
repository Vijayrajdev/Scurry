// swift-tools-version:5.9
import PackageDescription

// SwiftPM marks the app as made with the macOS 14 tools, and macOS then draws older controls instead of Liquid Glass.
// This names the tools it's really made with. It still runs on macOS 14.
let tools = "26.0"

let package = Package(
    name: "Scurry",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ScurryCore"),
        .executableTarget(name: "Scurry", dependencies: ["ScurryCore"], linkerSettings: [
            .unsafeFlags(["-platform_version", "macos", "14.0", tools].flatMap { ["-Xlinker", $0] }),
        ]),
        .testTarget(name: "ScurryCoreTests", dependencies: ["ScurryCore"]),
    ]
)
