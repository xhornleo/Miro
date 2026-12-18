// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Miro",
    platforms: [
        .macOS("26.0")
    ],
    products: [
        .executable(name: "Miro", targets: ["Miro"])
    ],
    targets: [
        .executableTarget(
            name: "Miro",
            path: "Sources/Miro",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "MiroTests",
            dependencies: ["Miro"],
            path: "Tests/MiroTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
