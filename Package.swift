// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Heatcheck",
    platforms: [.macOS(.v14)],
    targets: [
        // Small C layer for the read-only system calls that are awkward from Swift:
        // SMC fan/temperature keys, HID temperature sensors, the CPU speed limit, swap and process folders.
        .target(name: "CSensors", path: "Sources/CSensors",
                linkerSettings: [.linkedFramework("IOKit")]),
        .executableTarget(name: "Heatcheck", dependencies: ["CSensors"], path: "Sources/Heatcheck",
                          swiftSettings: [.swiftLanguageMode(.v5)],
                          linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("ServiceManagement")]),
    ]
)
