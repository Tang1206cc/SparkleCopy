// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SparkleCopy",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "SparkleCopy", targets: ["SparkleCopy"])],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.2")],
    targets: [
        .target(name: "CopyCore"),
        .executableTarget(name: "SparkleCopy", dependencies: ["CopyCore", .product(name: "Sparkle", package: "Sparkle")], resources: [.process("DistributionResources")]),
        .testTarget(name: "CopyCoreTests", dependencies: ["CopyCore"])
    ],
    swiftLanguageModes: [.v5]
)
