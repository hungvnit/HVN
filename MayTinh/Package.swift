// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MayTinh",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "MayTinh", path: "Sources/MayTinh")
    ]
)
