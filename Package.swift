// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DHD",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "DHD", path: "Sources/DHD")
    ]
)
