// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PrintDock",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "PrintDock", path: "Sources/PrintDock")
    ]
)
