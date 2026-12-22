// swift-tools-version: 6.0
import PackageDescription

// Spiellogik ohne Oberfläche: läuft und testet sich auch unter Linux (kein UIKit, kein SwiftUI).
let package = Package(
    name: "WerwolfKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "WerwolfKit", targets: ["WerwolfKit"])],
    targets: [
        .target(name: "WerwolfKit"),
        .testTarget(name: "WerwolfKitTests", dependencies: ["WerwolfKit"], resources: [.copy("Fixtures")]),
    ]
)
