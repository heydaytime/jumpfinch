// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Jumpfinch",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "Jumpfinch", targets: ["Jumpfinch"]),
    ],
    targets: [
        .target(name: "JumpfinchCore"),
        .executableTarget(name: "Jumpfinch", dependencies: ["JumpfinchCore"]),
        .testTarget(name: "JumpfinchCoreTests", dependencies: ["JumpfinchCore"]),
        .testTarget(name: "JumpfinchTests", dependencies: ["Jumpfinch"]),
    ]
)
