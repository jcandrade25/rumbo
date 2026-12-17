// swift-tools-version: 6.0
import PackageDescription

// The rules of the app, with no Apple framework in them: they are tested on Linux in a minute.
let package = Package(
    name: "RumboKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "RumboKit", targets: ["RumboKit"])],
    targets: [
        .target(name: "RumboKit"),
        .testTarget(name: "RumboKitTests", dependencies: ["RumboKit"]),
    ],
    swiftLanguageModes: [.v5]
)
