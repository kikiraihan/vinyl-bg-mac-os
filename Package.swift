// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "VinylBG",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "VinylBG",
            path: "Sources/VinylBG"
        )
    ]
)
