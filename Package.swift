// swift-tools-version: 6.0
import Foundation
import PackageDescription

let cltTestingMacroPlugin = "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
let testSwiftSettings: [SwiftSetting] = FileManager.default.fileExists(atPath: cltTestingMacroPlugin)
    ? [.unsafeFlags(["-load-plugin-library", cltTestingMacroPlugin])]
    : []

let package = Package(
    name: "Clippy",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(name: "ClippyCore", targets: ["ClippyCore"]),
        .executable(name: "Clippy", targets: ["ClippyApp"])
    ],
    targets: [
        .target(
            name: "ClippyCore",
            path: "Sources/ClippyCore"
        ),
        .executableTarget(
            name: "ClippyApp",
            dependencies: ["ClippyCore"],
            path: "Sources/ClippyApp"
        ),
        .testTarget(
            name: "ClippyCoreTests",
            dependencies: ["ClippyCore"],
            path: "Tests/ClippyCoreTests",
            swiftSettings: testSwiftSettings
        )
    ]
)
