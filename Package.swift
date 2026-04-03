// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PretextSwift",
    platforms: [.macOS(.v13), .iOS(.v16), .tvOS(.v16), .watchOS(.v9), .macCatalyst(.v16)],
    products: [
        .library(name: "PretextSwift", targets: ["PretextSwift"]),
    ],
    targets: [
        .target(name: "PretextSwift"),
        .executableTarget(
            name: "PretextDemos",
            dependencies: ["PretextSwift"],
            path: "Examples/PretextDemos"
        ),
        .testTarget(
            name: "PretextSwiftTests",
            dependencies: ["PretextSwift"]
        ),
    ]
)
