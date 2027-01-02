// swift-tools-version:5.9
import PackageDescription

// SwiftPM marks the app as made with the macOS 14 tools, and macOS then draws older controls instead of Liquid Glass.
// This names the tools it's really made with. It still runs on macOS 14.
let tools = "26.0"

let package = Package(
    name: "Scurry",
    platforms: [.macOS(.v14)],
    // Installs updates. It's the only code here that Scurry didn't write, so its version is fixed.
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.2")],
    targets: [
        .target(name: "ScurryCore"),
        .executableTarget(name: "Scurry", dependencies: ["ScurryCore", .product(name: "Sparkle", package: "Sparkle")], linkerSettings: [
            .unsafeFlags(["-platform_version", "macos", "14.0", tools].flatMap { ["-Xlinker", $0] } + ["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
        ]),
        .testTarget(name: "ScurryCoreTests", dependencies: ["ScurryCore"]),
    ]
)
