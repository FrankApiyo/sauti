// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Sauti",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.7"),
    ],
    targets: [
        .target(name: "SautiCore"),
        .executableTarget(
            name: "Sauti",
            dependencies: ["SautiCore", .product(name: "FluidAudio", package: "FluidAudio")],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFAudio"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("Carbon"),
            ]
        ),
        .testTarget(name: "SautiCoreTests", dependencies: ["SautiCore"]),
    ]
)
