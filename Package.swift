// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ColorLab",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "ColorLab",
            path: "Sources/ColorLab"
        )
    ]
)
