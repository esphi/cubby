// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Kutu",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Otomatik güncelleme (MIT). Çerçeve derle.sh ile uygulamanın içine konur.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0")
    ],
    targets: [
        .executableTarget(
            name: "Kutu",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/Kutu",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "KutuTests", dependencies: ["Kutu"], path: "Tests/KutuTests", swiftSettings: [.swiftLanguageMode(.v5)])
    ]
)
