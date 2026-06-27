// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftWhale",
    defaultLocalization: "en",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "SwiftWhale", targets: ["SwiftWhale"]),
    ],
    targets: [
        .executableTarget(
            name: "SwiftWhale",
            dependencies: [],
            path: "Sources/SwiftWhale",
            resources: [.process("Resources")],
            swiftSettings: [
                .unsafeFlags(["-parse-as-library"]),
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
            ]
        ),
    ]
)
