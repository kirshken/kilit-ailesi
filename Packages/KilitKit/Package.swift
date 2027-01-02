// swift-tools-version:5.9
import PackageDescription

// Ortak paket: namaz vakti kilidi ve bağımlılık uygulamaları aynı paketi kullanır.
// KilitCore her platformda derlenir (Linux'ta test edilebilir).
// KilitBlocking ve KilitDesign yalnızca iOS'ta (Ekran Süresi ve SwiftUI) derlenir.
let package = Package(
    name: "KilitKit",
    defaultLocalization: "tr",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "KilitCore", targets: ["KilitCore"]),
        .library(name: "KilitBlocking", targets: ["KilitBlocking"]),
        .library(name: "KilitDesign", targets: ["KilitDesign"]),
    ],
    targets: [
        .target(name: "KilitCore"),
        .target(name: "KilitBlocking", dependencies: ["KilitCore"]),
        .target(name: "KilitDesign", dependencies: ["KilitCore"]),
        .testTarget(name: "KilitCoreTests", dependencies: ["KilitCore"]),
    ]
)
