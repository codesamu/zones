// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WindowManager",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "WindowManagerCore", targets: ["WindowManagerCore"]),
        .executable(name: "WindowManager", targets: ["WindowManager"]),
    ],
    targets: [
        .target(
            name: "WindowManagerCore",
            path: "Sources/WindowManagerCore"
        ),
        .executableTarget(
            name: "WindowManager",
            dependencies: ["WindowManagerCore"],
            path: "Sources/WindowManager"
        ),
        // Pure layout and shortcut checks. Runs without XCTest:
        //   swift run LayoutTests
        .executableTarget(
            name: "LayoutTests",
            dependencies: ["WindowManagerCore"],
            path: "Tests/LayoutTests"
        ),
    ]
)
