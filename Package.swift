// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Yonder",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Yonder", path: "Sources/Yonder"),
        .testTarget(name: "YonderTests", dependencies: ["Yonder"], path: "Tests/YonderTests"),
    ]
)
