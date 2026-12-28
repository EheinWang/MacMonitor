// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacMonitor",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MonitorCore", targets: ["MonitorCore"]),
        .executable(name: "MacMonitor", targets: ["MenuBar"]),
        .executable(name: "mac-monitor", targets: ["MonitorCLI"])
    ],
    targets: [
        .target(name: "Hardware", linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "MonitorCore", dependencies: ["Hardware"]),
        .executableTarget(name: "MenuBar", dependencies: ["MonitorCore"]),
        .executableTarget(name: "MonitorCLI", dependencies: ["MonitorCore"]),
        .testTarget(name: "MonitorCoreTests", dependencies: ["MonitorCore"])
    ]
)
