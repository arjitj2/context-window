// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ContextWindow",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ContextWindow", targets: ["ContextWindow"]),
        .executable(name: "cw-hook", targets: ["cw-hook"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .target(name: "ContextWindowCore"),
        .target(name: "ContextWindowGames"),
        .executableTarget(name: "cw-hook", dependencies: ["ContextWindowCore"]),
        .executableTarget(
            name: "ContextWindow",
            dependencies: [
                "ContextWindowCore",
                "ContextWindowGames",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)],
            // Sparkle.framework is embedded in Contents/Frameworks by scripts/build-app.sh.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(
            name: "ContextWindowCoreTests",
            dependencies: ["ContextWindowCore"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(name: "ContextWindowGamesTests", dependencies: ["ContextWindowGames"]),
    ]
)
