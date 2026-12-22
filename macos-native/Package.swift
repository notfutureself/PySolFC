// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "PySolNative",
    platforms: [
        .macOS("27.0")
    ],
    products: [
        .library(name: "PySolEngine", targets: ["PySolEngine"]),
        .executable(name: "PySolApp", targets: ["PySolApp"]),
        .executable(name: "SolvableDealTool", targets: ["SolvableDealTool"])
    ],
    targets: [
        .target(
            name: "PySolEngine",
            path: "Sources/PySolEngine",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "PySolApp",
            dependencies: ["PySolEngine"],
            path: "Sources/PySolApp",
            // SwiftPM does not compile .metal files. The shader source ships as a resource so
            // `swift run` / `swift test` can compile it at runtime; scripts/build-app.sh compiles
            // it into default.metallib for the app bundle.
            resources: [.copy("Shaders")],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "SolvableDealTool",
            dependencies: ["PySolEngine"],
            path: "Sources/SolvableDealTool",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "PySolEngineTests",
            dependencies: ["PySolEngine"],
            path: "Tests/PySolEngineTests",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "PySolAppTests",
            dependencies: ["PySolApp"],
            path: "Tests/PySolAppTests",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
