// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Thinglet",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Thinglet"),
        .testTarget(name: "ThingletTests", dependencies: ["Thinglet"]),
    ]
)
