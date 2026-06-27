// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftWhale",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "SwiftWhale", targets: ["SwiftWhale"]),
    ],
    targets: [
        .executableTarget(
            name: "SwiftWhale",
            dependencies: [],
            path: "Sources/SwiftWhale",
            swiftSettings: [
                .unsafeFlags(["-parse-as-library"]),
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
            ]
        ),
    ]
)
