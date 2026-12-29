// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Jumpfinch",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "Jumpfinch", targets: ["Jumpfinch"]),
        .executable(name: "jumpfinch-keyboardd", targets: ["jumpfinch-keyboardd"]),
    ],
    targets: [
        .target(name: "JumpfinchCore"),
        .executableTarget(name: "Jumpfinch", dependencies: ["JumpfinchCore"]),
        .executableTarget(name: "jumpfinch-keyboardd", dependencies: ["JumpfinchCore"]),
        .testTarget(name: "JumpfinchCoreTests", dependencies: ["JumpfinchCore"]),
        .testTarget(name: "JumpfinchTests", dependencies: ["Jumpfinch"]),
    ]
)
