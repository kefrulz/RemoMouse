// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "RemoMouse",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "RemoMouseDomain", targets: ["RemoMouseDomain"]),
        .library(name: "RemoMouseHardware", targets: ["RemoMouseHardware"]),
        .library(name: "RemoMouseCapture", targets: ["RemoMouseCapture"]),
        .executable(name: "RemoMouseProbe", targets: ["RemoMouseProbe"]),
        .executable(name: "RemoMouse", targets: ["RemoMouseApp"]),
    ],
    targets: [
        .target(
            name: "RemoMouseDomain",
            linkerSettings: [.linkedFramework("CryptoKit")]
        ),
        .target(
            name: "RemoMouseHardware",
            dependencies: ["RemoMouseDomain", "CMultitouchBridge"],
            linkerSettings: [
                .linkedFramework("CoreHID"),
                .linkedFramework("GameController"),
                .linkedFramework("IOKit"),
            ]
        ),
        .target(
            name: "CMultitouchBridge",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .target(
            name: "RemoMouseCapture",
            dependencies: ["RemoMouseDomain", "RemoMouseHardware"],
            linkerSettings: [.linkedFramework("CryptoKit")]
        ),
        .executableTarget(
            name: "RemoMouseProbe",
            dependencies: [
                "RemoMouseDomain",
                "RemoMouseHardware",
                "RemoMouseCapture",
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
            ]
        ),
        .executableTarget(
            name: "RemoMouseApp",
            dependencies: ["RemoMouseHardware"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("SwiftUI"),
            ]
        ),
        .testTarget(
            name: "RemoMouseDomainTests",
            dependencies: ["RemoMouseDomain"]
        ),
        .testTarget(
            name: "RemoMouseHardwareTests",
            dependencies: ["RemoMouseHardware"]
        ),
        .testTarget(
            name: "RemoMouseCaptureTests",
            dependencies: ["RemoMouseCapture"]
        ),
        .testTarget(
            name: "RemoMouseAppTests",
            dependencies: ["RemoMouseApp"]
        ),
    ]
)
