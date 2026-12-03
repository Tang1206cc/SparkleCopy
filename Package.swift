// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SparkleCopy",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "SparkleCopy", targets: ["SparkleCopy"])],
    targets: [
        .target(name: "CopyCore"),
        .executableTarget(name: "SparkleCopy", dependencies: ["CopyCore"], resources: [.process("FeedbackResources")]),
        .testTarget(name: "CopyCoreTests", dependencies: ["CopyCore"])
    ],
    swiftLanguageModes: [.v5]
)
