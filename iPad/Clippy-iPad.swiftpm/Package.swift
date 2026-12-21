// swift-tools-version: 5.9
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "Clippy",
    platforms: [
        .iOS("17.0")
    ],
    products: [
        .iOSApplication(
            name: "Clippy",
            targets: ["AppModule"],
            bundleIdentifier: "com.samaysalunke.clippy.ipad",
            teamIdentifier: "",
            displayVersion: "2.1.5",
            bundleVersion: "215",
            appIcon: .asset("AppIcon"),
            accentColor: .presetColor(.blue),
            supportedDeviceFamilies: [
                .pad,
                .phone
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ],
            appCategory: .productivity
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: "."
        )
    ]
)
